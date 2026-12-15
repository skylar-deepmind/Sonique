#if os(macOS)
  import Accelerate
  import Foundation

  /// Uniform overlap-add convolution. Each real input is convolved with a complex response
  /// whose real and imaginary outputs are the left and right ear. One hop of latency.
  final class MusicRoom {
    private static let logSize: vDSP_Length = 9
    static let hop = 256
    private static let size = 2 * hop

    private final class Spectrum {
      private let storage: UnsafeMutablePointer<Float>
      let split: DSPSplitComplex

      init() {
        storage = .allocate(capacity: 2 * size)
        split = DSPSplitComplex(realp: storage, imagp: storage + size)
        clear()
      }

      func clear() { storage.update(repeating: 0, count: 2 * size) }
      deinit { storage.deallocate() }

      func transform(_ fft: FFTSetup, inverse: Bool = false) {
        var data = split
        vDSP_fft_zip(
          fft, &data, 1, logSize, inverse ? FFTDirection(FFT_INVERSE) : FFTDirection(FFT_FORWARD))
      }

      func accumulate(_ signal: Spectrum, _ kernel: Spectrum) {
        var x = signal.split
        var h = kernel.split
        var sum = split
        var dest = sum
        vDSP_zvma(&x, 1, &h, 1, &sum, 1, &dest, 1, vDSP_Length(size))
      }
    }

    private final class Path {
      let history: [Spectrum]
      let response: [Spectrum]

      init(_ fft: FFTSetup, left: [Float], right: [Float], count: Int) {
        history = (0..<count).map { _ in Spectrum() }
        response = (0..<count).map { index in
          let block = Spectrum()
          for i in 0..<min(hop, left.count - index * hop) {
            block.split.realp[i] = left[index * hop + i]
            block.split.imagp[i] = right[index * hop + i]
          }
          block.transform(fft)
          return block
        }
      }
    }

    private let fft: FFTSetup
    private let paths: [Path]
    private let bands: [Range<Int>]
    private let sum = Spectrum()
    private let control: MusicTuning.Control
    private let rate: Double
    private let smoothing: Float
    private var head = 0
    private var offset = 0
    private var settings: MusicMix
    private var target: Mix
    private var current: Mix
    private var low = SIMD2<Float>.zero
    private var filtered = SIMD2<Float>.zero
    private var left = [SIMD4<Float>](repeating: .zero, count: size)
    private var right = [SIMD4<Float>](repeating: .zero, count: size)

    /// Keep the four arrival ranges separate until playback, so a drag never rebuilds the FFT.
    private struct Mix {
      var gains: SIMD4<Float>
      var tone: Float

      init(_ mix: MusicMix, rate: Double) {
        let d = Float(mix.distance / 100)
        let direct = pow(1 - d, 2.5)
        let shape: SIMD4<Float>
        switch mix.scene {
        case .cafe: shape = SIMD4(4 * direct, 2 * (1 - d), min(1, 2 * (1 - d)), 1)
        case .ceiling: shape = SIMD4(6 * direct, 1.1 * (1 - d), min(0.85, 2.5 * (1 - d)), 1)
        case .distant: shape = SIMD4(direct, 0.45 * (1 - d), 1 - d, 1)
        }
        let level = Float(pow(10, mix.level / 20))
        gains = shape * (level * 0.75 / sqrt((shape * shape).sum()))
        let frequency = 900 * pow(20, mix.brightness / 100)
        tone = Float(1 - exp(-2 * Double.pi * frequency / rate))
      }
    }

    static func arrivalRanges(rate: Double, length: Int) -> [Range<Int>] {
      let count = (length + hop - 1) / hop
      let early = Int((rate * 0.04 / Double(hop)).rounded())
      let late = Int((rate * 0.08 / Double(hop)).rounded())
      return [0..<1, 1..<early, early..<late, late..<count]
    }

    init(rate: Double, control: MusicTuning.Control, response: RoomResponse? = nil) throws {
      let planes = try (response ?? RoomResponse.load(rate: rate)).planes
      let length = planes.first?.count ?? 0
      guard planes.count == 4, planes.allSatisfy({ $0.count == length }), length > Int(rate * 0.1)
      else { throw XM5Audio.Failure.spatial }
      let count = (length + Self.hop - 1) / Self.hop
      let ranges = Self.arrivalRanges(rate: rate, length: length)
      var normalized = planes
      for range in ranges {
        let indices = range.lowerBound * Self.hop..<min(length, range.upperBound * Self.hop)
        var energy: Float = 0
        for plane in planes {
          for i in indices { energy += plane[i] * plane[i] }
        }
        guard energy.isFinite, energy > 1e-10 else { throw XM5Audio.Failure.spatial }
        let scale = 1 / sqrt(energy)
        for channel in 0..<4 {
          for i in indices { normalized[channel][i] *= scale }
        }
      }
      guard let setup = vDSP_create_fftsetup(Self.logSize, FFTRadix(kFFTRadix2))
      else { throw XM5Audio.Failure.spatial }
      fft = setup
      paths = [0, 2].map {
        Path(setup, left: normalized[$0], right: normalized[$0 + 1], count: count)
      }
      bands = ranges
      self.control = control
      self.rate = rate
      smoothing = Float(1 - exp(-1 / (rate * 0.025)))
      settings = control.withLock { $0 }
      target = Mix(settings, rate: rate)
      current = target
    }

    deinit { vDSP_destroy_fftsetup(fft) }

    private func convolve() {
      for path in paths { path.history[head].transform(fft) }
      for band in 0..<4 {
        sum.clear()
        for path in paths {
          for part in bands[band] {
            let index = head >= part ? head - part : head - part + path.history.count
            sum.accumulate(path.history[index], path.response[part])
          }
        }
        sum.transform(fft, inverse: true)
        let scale = 1 / Float(Self.size)
        for i in 0..<Self.hop {
          let next = i + Self.hop
          left[i][band] = left[next][band] + sum.split.realp[i] * scale
          right[i][band] = right[next][band] + sum.split.imagp[i] * scale
          left[next][band] = sum.split.realp[next] * scale
          right[next][band] = sum.split.imagp[next] * scale
        }
      }
      head = (head + 1) % paths[0].history.count
      for path in paths { path.history[head].clear() }
    }

    func process(
      _ input: UnsafePointer<Float>, into output: UnsafeMutablePointer<Float>, frames: Int
    ) -> Bool {
      if let mix = control.withLockIfAvailable({ $0 }), mix != settings {
        settings = mix
        target = Mix(mix, rate: rate)
      }
      for i in 0..<frames {
        let j = i * 2
        for channel in 0...1 {
          let value = input[j + channel]
          paths[channel].history[head].split.realp[offset] =
            value.isFinite ? min(1, max(-1, value)) : 0
        }
        current.gains += (target.gains - current.gains) * smoothing
        current.tone += (target.tone - current.tone) * smoothing
        let sample = SIMD2(
          (left[offset] * current.gains).sum(), (right[offset] * current.gains).sum())
        low += (sample - low) * current.tone
        filtered += (low - filtered) * current.tone
        guard filtered.x.isFinite && filtered.y.isFinite else { return false }
        let peak = max(abs(filtered.x), abs(filtered.y))
        let excess = max(0, peak - 0.8)
        let gain: Float = peak > 0.8 ? (0.8 + 0.18 * excess / (0.18 + excess)) / peak : 1
        output[j] = filtered.x * gain
        output[j + 1] = filtered.y * gain
        offset += 1
        if offset == Self.hop {
          convolve()
          offset = 0
        }
      }
      return true
    }
  }
#endif
