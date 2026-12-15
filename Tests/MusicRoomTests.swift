#if os(macOS)
  import Foundation
  import Testing
  @testable import SoniqueKit

  @MainActor @Test func independentMusicPreferencesSurviveRelaunchWithoutStartingAudio() throws {
    let name = "SoniqueTests.\(UUID())"
    let store = try #require(UserDefaults(suiteName: name))
    defer { store.removePersistentDomain(forName: name) }
    let tuning = MusicTuning(defaults: store)
    let music = BackgroundMusic(tuning: tuning) { _ in
      Issue.record("Editing cannot start audio")
      throw XM5Audio.Failure.unavailable
    }
    music.update(output: 8)
    #expect(tuning.current.scene == .natural)
    tuning.select(.distant)
    tuning.adjust(\.distance, to: 99)
    tuning.adjust(\.level, to: -35)
    tuning.select(.cafe)
    tuning.adjust(\.brightness, to: 12)
    tuning.adjust(\.distance, to: .nan)
    tuning.adjust(\.level, to: 1)
    #expect(tuning.current.distance == MusicScene.cafe.initial.distance)
    #expect(tuning.current.level == MusicScene.cafe.initial.level)
    #expect(tuning.control.withLock { $0 } == tuning.current)
    let fresh = MusicTuning(defaults: store)
    #expect(fresh.current == tuning.current)
    fresh.select(.distant)
    #expect(fresh.current.distance == 99 && fresh.current.level == -35)
    fresh.reset()
    #expect(fresh.current == MusicScene.distant.initial)
    fresh.select(.cafe)
    #expect(fresh.current.brightness == 12)
    #expect(music.status == .off)
  }

  private func renderRoom(_ room: MusicRoom, _ input: [Float], chunk: Int = 512) -> [Float] {
    var output = [Float](repeating: 0, count: input.count)
    input.withUnsafeBufferPointer { src in
      output.withUnsafeMutableBufferPointer { dst in
        for start in stride(from: 0, to: input.count, by: chunk * 2) {
          let count = min(chunk, (input.count - start) / 2)
          let ok = room.process(
            src.baseAddress! + start, into: dst.baseAddress! + start, frames: count)
          if !ok { Issue.record("Failed to render audio") }
        }
      }
    }
    return output
  }

  @Test(arguments: [44100.0, 48000.0])
  func musicRoomDistanceAndLevelAreIndependent(rate: Double) throws {
    let response = try RoomResponse.simulated(rate: rate)
    var impulse = [Float](repeating: 0, count: Int(rate * 2))
    impulse[510] = 1
    func energy(_ mix: MusicMix, chunk: Int = 512) throws -> (Float, Float) {
      let room = try MusicRoom(rate: rate, control: .init(initialState: mix), response: response)
      let data = renderRoom(room, impulse, chunk: chunk)
      #expect(data.prefix(510 + MusicRoom.hop * 2).allSatisfy { abs($0) < 0.00001 })
      #expect(data.suffix(1024).allSatisfy { abs($0) < 0.00001 })
      let split = Int(rate * 0.12)
      let early = data.prefix(split).reduce(Float.zero) { $0 + $1 * $1 }
      let late = data.dropFirst(split).reduce(Float.zero) { $0 + $1 * $1 }
      return (early, late)
    }
    var mix = MusicScene.cafe.initial
    let near = try energy(mix, chunk: 257)
    let large = try energy(mix, chunk: 4096)
    #expect(near == large)
    mix.distance = 96
    let far = try energy(mix)
    #expect(far.0 / far.1 < near.0 / near.1 * 0.1)
    mix.level -= 10
    let quiet = try energy(mix)
    #expect(abs(quiet.0 / far.0 - 0.1) < 0.001)
    #expect(abs(quiet.1 / far.1 - 0.1) < 0.001)
  }

  @Test func musicRoomAppliesLiveChangesWithoutReplacingSession() throws {
    let mix = MusicScene.cafe.initial
    let control = MusicTuning.Control(initialState: mix)
    let room = try MusicRoom(rate: 48000, control: control)
    // A repeating 8 kHz tone exposes both gain and low-pass changes after settling.
    let tone = (0..<48000).map { Float(0.1 * sin(Double($0) * .pi / 3)) }
    let signal = tone.flatMap { [$0, $0] }
    func rms() -> Float {
      let data = renderRoom(room, signal)
      return sqrt(data.suffix(24000).reduce(Float.zero) { $0 + $1 * $1 } / 24000)
    }
    let initial = rms()
    #expect(initial > 0.000001)
    control.withLock { $0.level -= 20 }
    let quieter = rms()
    #expect(abs(quieter / initial - 0.1) < 0.005)
    control.withLock { $0.brightness = 0 }
    #expect(rms() < quieter * 0.1)
  }

  @Test(arguments: [44100.0, 48000.0])
  func naturalPreservesStereoAndAddsOnlyDelayedSound(rate: Double) throws {
    let response = try RoomResponse.simulated(rate: rate)
    var mix = MusicScene.natural.initial
    mix.level = 0
    mix.distance = 0
    let bypass = try MusicRoom(rate: rate, control: .init(initialState: mix), response: response)
    let source = (0..<10000).map { Float(($0 * 13) % 65 - 32) / 32 }
    let zeros = [Float](repeating: 0, count: 2 * MusicRoom.hop)
    let reference = renderRoom(bypass, source + zeros, chunk: 257)
    #expect(reference.elementsEqual(zeros + source))

    var tap = [Float](repeating: 0, count: Int(rate * 2))
    tap[0] = -0.75
    tap[1] = 0.5
    let natural = MusicScene.natural.initial
    let room = try MusicRoom(rate: rate, control: .init(initialState: natural), response: response)
    let audio = renderRoom(room, tap, chunk: 257)
    let first = 2 * MusicRoom.hop
    let scale = Float(pow(10, natural.level / 20))
    #expect(audio[first] == tap[0] * scale)
    #expect(audio[first + 1] == tap[1] * scale)
    #expect(audio[(first + 2)..<(first * 2)].allSatisfy { $0 == 0 })
    let tail = audio.dropFirst(first * 2).reduce(Float.zero) { $0 + $1 * $1 }
    let direct = audio[first] * audio[first] + audio[first + 1] * audio[first + 1]
    #expect(tail > 0 && tail < direct * 0.04)
  }

  @Test func musicRoomHandlesRepeatedChangesAndSilence() throws {
    let control = MusicTuning.Control(initialState: MusicScene.distant.initial)
    let room = try MusicRoom(rate: 44100, control: control)
    var signal = [Float](repeating: 1, count: 4096)
    signal[0] = .nan
    signal[1] = .infinity
    for i in stride(from: 4, to: signal.count, by: 18) { signal[i] = -1 }
    var peak: Float = 0
    for i in 0..<18 {
      var mix = MusicScene.allCases[i % MusicScene.allCases.count].initial
      mix.level = i.isMultiple(of: 2) ? 0 : -42
      mix.brightness = i.isMultiple(of: 2) ? 100 : 0
      control.withLock { [mix] in $0 = mix }
      let data = renderRoom(room, signal, chunk: 257)
      #expect(data.allSatisfy { $0.isFinite && abs($0) < 1 })
      peak = max(peak, data.map(abs).max()!)
    }
    #expect(peak > 0.001)
    let silence = renderRoom(room, [Float](repeating: 0, count: 88200))
    #expect(silence.suffix(1024).allSatisfy { abs($0) < 0.00001 })
  }

  @Test func musicRoomChecksLocalResponseAndStereoRouting() throws {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = folder.appending(path: "cafe-48000.f32")
    try Data([1, 2, 3]).write(to: file)
    #expect(RoomResponse.read(root: folder, rate: 48000) == nil)
    var samples = [Float](repeating: 0, count: 120000)
    for path in 0..<4 {
      for i in [0, 384, 2400, 5100] {
        samples[path * 30000 + i + 25 * path] = 0.1
      }
    }
    try samples.withUnsafeBytes { try Data($0).write(to: file) }
    let response = try #require(RoomResponse.read(root: folder, rate: 48000))
    for source in 0...1 {
      var signal = [Float](repeating: 0, count: 2400)
      signal[source] = 1
      let room = try MusicRoom(
        rate: 48000, control: .init(initialState: MusicScene.cafe.initial), response: response)
      let output = renderRoom(room, signal)
      for ear in 0...1 {
        let frame = MusicRoom.hop + 25 * (2 * source + ear)
        #expect(output[2 * frame + ear] > 0.001)
        #expect(abs(output[2 * (frame - 1) + ear]) < 0.000001)
      }
    }
    samples[0] = .nan
    try samples.withUnsafeBytes { try Data($0).write(to: file) }
    #expect(RoomResponse.read(root: folder, rate: 48000) == nil)
  }
#endif
