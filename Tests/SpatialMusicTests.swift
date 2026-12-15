#if os(macOS)
  import CoreAudio
  import Foundation
  import Testing
  @testable import SoniqueKit

  private func process(_ input: [Float], rate: Double, chunk: Int = 512) throws -> [Float] {
    let render = try XM5Audio.Render(rate: rate)
    var output = [Float](repeating: 0, count: input.count)
    input.withUnsafeBytes { source in
      output.withUnsafeMutableBytes { sink in
        for start in stride(from: 0, to: source.count, by: chunk * 8) {
          let count = UInt32(min(source.count - start, chunk * 8))
          var incoming = AudioBufferList(
            mNumberBuffers: 1,
            mBuffers: AudioBuffer(
              mNumberChannels: 2, mDataByteSize: count,
              mData: UnsafeMutableRawPointer(mutating: source.baseAddress!.advanced(by: start))))
          var outgoing = AudioBufferList(
            mNumberBuffers: 1,
            mBuffers: AudioBuffer(
              mNumberChannels: 2, mDataByteSize: count, mData: sink.baseAddress!.advanced(by: start)
            ))
          render.run(&incoming, &outgoing)
        }
      }
    }
    #expect(!render.status.withLock { $0.invalid })
    return output
  }

  @Test func speakersAreAboveAndBehindTheDefaultListener() {
    #expect(SpatialMusic.leftSpeaker.x < 0)
    #expect(SpatialMusic.rightSpeaker.x > 0)
    for point in [SpatialMusic.leftSpeaker, SpatialMusic.rightSpeaker] {
      #expect(point.y > 0 && point.z > 0)
    }
  }

  @Test(arguments: [44100.0, 48000.0])
  func eachSpeakerReachesTheNearEarFirst(rate: Double) throws {
    for channel in 0...1 {
      var input = [Float](repeating: 0, count: Int(rate * 2))
      input[channel] = 1
      let samples = try process(input, rate: rate)
      func peak(_ ear: Int) -> Int {
        (0..<128).max { abs(samples[2 * $0 + ear]) < abs(samples[2 * $1 + ear]) }!
      }
      let near = peak(channel)
      let far = peak(1 - channel)
      #expect(near < far && far - near < Int(rate * 0.001))
      #expect(abs(samples[near * 2 + channel]) > abs(samples[far * 2 + 1 - channel]))
      func energy(_ start: Double, _ end: Double) -> Float {
        samples[Int(start * rate) * 2..<Int(end * rate) * 2].reduce(0) { $0 + $1 * $1 }
      }
      let direct = energy(0, 0.01)
      let room = energy(0.01, 0.40)
      #expect(direct > 0.005 && direct < 0.5)
      #expect(room > direct * 0.05 && room < direct * 2)
      #expect(energy(0.75, 1) < room * 0.001)
    }
  }

  @Test func centeredMusicKeepsSeparateEarCuesAcrossBufferBoundaries() throws {
    var input = [Float](repeating: 0, count: 16000)
    input[510] = 1
    input[511] = 1
    let small = try process(input, rate: 44100, chunk: 257)
    let large = try process(input, rate: 44100, chunk: 4096)
    let difference = stride(from: 510, to: 1000, by: 2).reduce(Float(0)) {
      $0 + abs(small[$1] - small[$1 + 1])
    }
    #expect(difference > 0.05)
    #expect(small.prefix(510).allSatisfy { abs($0) < 0.00001 })
    let delta = zip(small, large).map { abs($0 - $1) }.max()!
    #expect(delta < 0.0001)
  }

  @Test func fullScaleAndInvalidSamplesRemainBounded() throws {
    var input = [Float](repeating: 1, count: 88200)
    input[0] = .nan
    input[1] = .infinity
    for i in stride(from: 0, to: 44100, by: 38) { input[i] = -1 }
    let output = try process(input, rate: 44100)
    #expect(output.allSatisfy { $0.isFinite && abs($0) < 1 })
    #expect(output.contains { abs($0) > 0.1 })
  }
#endif
