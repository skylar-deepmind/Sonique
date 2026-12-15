#if os(macOS)
  import CoreAudio
  import Foundation
  import Testing
  import os
  @testable import SoniqueKit

  private let wh = Output(name: "WH-1000XM5", bluetooth: true, current: true, routeID: 8)

  @Test func onlyOneCurrentBluetoothWHCanOfferBackgroundMusic() {
    var state = ClipState()
    state.refresh { [wh] }
    #expect(state.xm5Output == 8)
    #expect(state.detection == .missing)
    let duplicate = Output(name: wh.name, bluetooth: true, current: false, routeID: 9)
    for outputs in [
      [], [duplicate], [wh, duplicate],
      [Output(name: wh.name, bluetooth: false, current: true, routeID: 4)],
      [Output(name: "WF-1000XM5", bluetooth: true, current: true, routeID: 5)],
      [Output(name: "WH-1000XM5 copy", bluetooth: true, current: true, routeID: 6)],
    ] {
      state.refresh { outputs }
      #expect(state.xm5Output == nil)
    }
  }

  @Test func callbackRejectsInvalidBuffersAndDistinguishesSilence() throws {
    let render = try XM5Audio.Render(
      rate: 44100, control: .init(initialState: MusicScene.cafe.initial))
    var samples = [Float](repeating: 0, count: 2048)
    var output = samples
    func run(_ channels: UInt32) {
      samples.withUnsafeMutableBytes { src in
        output.withUnsafeMutableBytes { dest in
          var inputList = AudioBufferList(
            mNumberBuffers: 1,
            mBuffers: AudioBuffer(
              mNumberChannels: channels, mDataByteSize: UInt32(src.count), mData: src.baseAddress))
          var outputList = AudioBufferList(
            mNumberBuffers: 1,
            mBuffers: AudioBuffer(
              mNumberChannels: 2, mDataByteSize: UInt32(dest.count), mData: dest.baseAddress))
          render.run(&inputList, &outputList)
        }
      }
    }
    run(2)
    #expect(!render.status.withLock { $0.audible })
    samples[0] = 1
    run(2)
    #expect(render.status.withLock { $0.audible && !$0.invalid })
    #expect(output.contains { abs($0) > 0.001 })
    run(1)
    #expect(render.status.withLock { $0.invalid })
  }

  @Test func rejectMonoIntegerAndUnsupportedRates() {
    var f = AudioStreamBasicDescription(
      mSampleRate: 44100, mFormatID: kAudioFormatLinearPCM,
      mFormatFlags: kAudioFormatFlagIsFloat, mBytesPerPacket: 8, mFramesPerPacket: 1,
      mBytesPerFrame: 8, mChannelsPerFrame: 2, mBitsPerChannel: 32, mReserved: 0)
    #expect(XM5Audio.supports(f))
    f.mSampleRate = 16000
    #expect(!XM5Audio.supports(f))
    f.mSampleRate = 48000
    f.mChannelsPerFrame = 1
    #expect(!XM5Audio.supports(f))
    f.mChannelsPerFrame = 2
    f.mFormatFlags = kAudioFormatFlagIsSignedInteger
    #expect(!XM5Audio.supports(f))
  }

  @MainActor private final class Routes {
    var outputs = [wh]
    func controller(_ music: BackgroundMusic) -> MacController {
      MacController(
        music: music, outputs: { self.outputs },
        routing: MacRouting(
          link: { .paired }, connect: { _ in Issue.record("Unexpected connection") },
          select: { _ in Issue.record("Unexpected selection") }), authorized: { true },
        exchange: { _, _ in
          Issue.record("Unexpected Clip request")
          throw ClipFailure.unsupported
        })
    }
  }

  @Test @MainActor func musicStartsOnlyOnTapAndStopsOnReplacement() async throws {
    let counts = OSAllocatedUnfairLock(initialState: [Int]())
    let music = BackgroundMusic { id in
      counts.withLock { $0.append(Int(id)) }
      return .init(healthy: { true }, stop: { counts.withLock { $0.append(-1) } })
    }
    let routes = Routes()
    let controller = routes.controller(music)
    controller.refreshAndRead()
    #expect(music.status == .off)
    routes.outputs[0].routeID = 9
    controller.setBackgroundMusic(true)
    #expect(music.status == .off)
    controller.setBackgroundMusic(true)
    controller.setBackgroundMusic(true)
    for _ in 0..<100 where music.status == .starting { try await Task.sleep(for: .milliseconds(2)) }
    #expect(music.status == .running)
    controller.refresh()
    #expect(music.status == .running)
    routes.outputs = []
    controller.refresh()
    routes.outputs = [wh]
    controller.refresh()
    #expect(music.status == .off)
    #expect(counts.withLock { $0 } == [9, -1])
  }

  @Test @MainActor func cancelledStartupReleasesLateSession() async throws {
    let stops = OSAllocatedUnfairLock(initialState: 0)
    let music = BackgroundMusic { _ in
      return .init(healthy: { true }, stop: { stops.withLock { $0 += 1 } })
    }
    music.update(output: 8)
    music.enable()
    music.stop()
    for _ in 0..<100 where stops.withLock({ $0 }) == 0 {
      try await Task.sleep(for: .milliseconds(2))
    }
    #expect(stops.withLock { $0 } == 1)
    #expect(music.status == .off)
  }

  @Test @MainActor func stoppedCallbackReleasesSessionOnce() async throws {
    let stops = OSAllocatedUnfairLock(initialState: 0)
    let music = BackgroundMusic { _ in
      .init(healthy: { false }, stop: { stops.withLock { $0 += 1 } })
    }
    music.update(output: 8)
    music.enable()
    for _ in 0..<100 {
      if case .failed = music.status { break }
      try await Task.sleep(for: .milliseconds(25))
    }
    #expect(music.status == .failed(XM5Audio.Failure.interrupted.message))
    music.stop()
    #expect(stops.withLock { $0 } == 1)
  }

  @Test @MainActor func failedStartDoesNotClaimPlayingOrRetry() async throws {
    let music = BackgroundMusic { _ in throw XM5Audio.Failure.silent }
    music.update(output: 8)
    music.enable()
    for _ in 0..<100 where music.status == .starting { try await Task.sleep(for: .milliseconds(2)) }
    music.update(output: 8)
    #expect(music.status == .failed(XM5Audio.Failure.silent.message))
    music.update(output: nil)
    #expect(music.status == .off)
  }
#endif
