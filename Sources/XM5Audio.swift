#if os(macOS)
  import CoreAudio
  import Foundation
  import os

  enum XM5Audio {
    static let privatePrefix = "local.sonique.room."

    enum Failure: Error {
      case oldSystem, format, unavailable, interrupted, silent, spatial

      var message: String {
        switch self {
        case .oldSystem: "背景音需要 macOS 14.2 或更高版本。"
        case .format: "请切回 WH-1000XM5 立体声输出后重试。"
        case .unavailable: "无法开启，请检查「隐私与安全性」里的系统录音权限。"
        case .interrupted: "背景音已停止，请检查耳机输出后重试。"
        case .spatial: "空间音频处理失败，背景音已停止。"
        case .silent: "未收到声音，请先播放音乐并允许系统录音，再开启背景音。"
        }
      }
    }

    static func start(_ id: UInt32, control: MusicTuning.Control) async throws
      -> BackgroundMusic.Session
    {
      guard #available(macOS 14.2, *) else { throw Failure.oldSystem }
      let pipe = Pipeline()
      do {
        try Task.checkCancellation()
        try pipe.open(id, control: control)
        for _ in 0..<40 {
          try await Task.sleep(for: .milliseconds(100))
          let signal = pipe.signal
          if signal.invalid { throw Failure.spatial }
          if signal.audible {
            try checkOutput(id)
            return BackgroundMusic.Session(healthy: { pipe.healthy }, stop: { pipe.close() })
          }
        }
        throw Failure.silent
      } catch {
        pipe.close()
        throw error
      }
    }

    private static func checkOutput(_ id: AudioDeviceID) throws {
      var state = ClipState()
      state.refresh(using: SystemAudio.read)
      guard state.xm5Output == id else { throw Failure.interrupted }
    }

    private static func selfProcess() throws -> AudioObjectID {
      var property = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
        mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
      var pid = getpid()
      var result = AudioObjectID(kAudioObjectUnknown)
      var size = UInt32(MemoryLayout.size(ofValue: result))
      guard
        AudioObjectGetPropertyData(
          AudioObjectID(kAudioObjectSystemObject), &property,
          UInt32(MemoryLayout.size(ofValue: pid)),
          &pid, &size, &result) == noErr, result != kAudioObjectUnknown
      else { throw Failure.unavailable }
      return result
    }

    private static func streamCount(_ id: AudioDeviceID, _ scope: AudioObjectPropertyScope) throws
      -> Int
    {
      var property = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyStreams, mScope: scope,
        mElement: kAudioObjectPropertyElementMain)
      var bytes: UInt32 = 0
      guard AudioObjectGetPropertyDataSize(id, &property, 0, nil, &bytes) == noErr else {
        throw Failure.format
      }
      return Int(bytes) / MemoryLayout<AudioStreamID>.stride
    }

    static func supports(_ format: AudioStreamBasicDescription) -> Bool {
      format.mFormatID == kAudioFormatLinearPCM && format.mChannelsPerFrame == 2
        && format.mBitsPerChannel == 32 && format.mBytesPerFrame == 8
        && format.mFormatFlags & kAudioFormatFlagIsFloat != 0
        && format.mFormatFlags & (kAudioFormatFlagIsNonInterleaved | kAudioFormatFlagIsBigEndian)
          == 0
        && (format.mSampleRate == 44100 || format.mSampleRate == 48000)
    }

    private static func rate(_ id: AudioDeviceID, _ scope: AudioObjectPropertyScope) throws
      -> Double
    {
      var property = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyStreamFormat, mScope: scope,
        mElement: kAudioObjectPropertyElementMain)
      var format = AudioStreamBasicDescription()
      var size = UInt32(MemoryLayout.size(ofValue: format))
      guard AudioObjectGetPropertyData(id, &property, 0, nil, &size, &format) == noErr,
        supports(format)
      else { throw Failure.format }
      return format.mSampleRate
    }

    struct Signal {
      var audible = false
      var invalid = false
      var last: UInt64 = 0
    }

    // Core Audio serializes this object's render calls. The UI reads only the small signal snapshot.
    final class Render: @unchecked Sendable {
      private let room: MusicRoom
      let status = OSAllocatedUnfairLock(initialState: Signal())

      init(rate: Double, control: MusicTuning.Control) throws {
        do { room = try MusicRoom(rate: rate, control: control) } catch { throw Failure.spatial }
      }

      func run(
        _ input: UnsafePointer<AudioBufferList>, _ output: UnsafeMutablePointer<AudioBufferList>
      ) {
        let source = input.pointee.mBuffers
        let sink = output.pointee.mBuffers
        guard input.pointee.mNumberBuffers == 1, output.pointee.mNumberBuffers == 1,
          source.mNumberChannels == 2, sink.mNumberChannels == 2,
          source.mDataByteSize == sink.mDataByteSize, source.mDataByteSize.isMultiple(of: 8),
          let src = source.mData?.assumingMemoryBound(to: Float.self),
          let dst = sink.mData?.assumingMemoryBound(to: Float.self)
        else {
          status.withLockIfAvailable { $0.invalid = true }
          return
        }
        let frames = Int(source.mDataByteSize) / 8
        guard room.process(src, into: dst, frames: frames) else {
          dst.update(repeating: 0, count: frames * 2)
          status.withLockIfAvailable { $0.invalid = true }
          return
        }
        var audible = false
        for i in 0..<(frames * 2) where abs(dst[i]) > 0.00001 {
          audible = true
          break
        }
        let now = DispatchTime.now().uptimeNanoseconds
        status.withLockIfAvailable { [audible] in
          $0.last = now
          $0.audible = $0.audible || audible
        }
      }
    }

    // Setup and teardown are sequential. Only Render is captured by the real-time block.
    @available(macOS 14.2, *)
    private final class Pipeline: @unchecked Sendable {
      private var tap = AudioObjectID(kAudioObjectUnknown)
      private var device = AudioObjectID(kAudioObjectUnknown)
      private var proc: AudioDeviceIOProcID?
      private var render: Render?
      private var started = false

      var signal: Signal { render?.status.withLock { $0 } ?? Signal() }
      var healthy: Bool {
        let sample = signal
        return !sample.invalid && DispatchTime.now().uptimeNanoseconds - sample.last < 1_000_000_000
      }

      func open(_ id: AudioDeviceID, control: MusicTuning.Control) throws {
        try checkOutput(id)
        guard try streamCount(id, kAudioDevicePropertyScopeOutput) == 1,
          try streamCount(id, kAudioDevicePropertyScopeInput) == 0
        else { throw Failure.format }
        let sampleRate = try rate(id, kAudioDevicePropertyScopeOutput)
        let renderer = try Render(rate: sampleRate, control: control)
        let uid = try SystemAudio.string(id, kAudioDevicePropertyDeviceUID)
        let description = CATapDescription(
          excludingProcesses: [try selfProcess()], deviceUID: uid, stream: 0)
        description.name = "Sonique"
        description.isPrivate = true
        description.muteBehavior = .mutedWhenTapped
        guard AudioHardwareCreateProcessTap(description, &tap) == noErr else {
          throw Failure.unavailable
        }
        try Task.checkCancellation()
        let composition: [String: Any] = [
          kAudioAggregateDeviceNameKey: "Sonique",
          kAudioAggregateDeviceUIDKey: privatePrefix + UUID().uuidString,
          kAudioAggregateDeviceIsPrivateKey: true,
          kAudioAggregateDeviceIsStackedKey: false,
          kAudioAggregateDeviceMainSubDeviceKey: uid,
          kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: uid]],
          kAudioAggregateDeviceTapListKey: [
            [
              kAudioSubTapUIDKey: description.uuid.uuidString,
              kAudioSubTapDriftCompensationKey: true,
            ]
          ],
        ]
        guard AudioHardwareCreateAggregateDevice(composition as CFDictionary, &device) == noErr
        else { throw Failure.unavailable }
        guard try streamCount(device, kAudioDevicePropertyScopeInput) == 1,
          try streamCount(device, kAudioDevicePropertyScopeOutput) == 1,
          try rate(device, kAudioDevicePropertyScopeInput) == sampleRate,
          try rate(device, kAudioDevicePropertyScopeOutput) == sampleRate
        else { throw Failure.format }

        render = renderer
        guard
          AudioDeviceCreateIOProcIDWithBlock(
            &proc, device, nil,
            { _, input, _, output, _ in
              renderer.run(input, output)
            }) == noErr, let proc
        else { throw Failure.unavailable }
        try Task.checkCancellation()
        try checkOutput(id)
        guard AudioDeviceStart(device, proc) == noErr else { throw Failure.unavailable }
        started = true
      }

      func close() {
        if let proc {
          if started { AudioDeviceStop(device, proc) }
          AudioDeviceDestroyIOProcID(device, proc)
          self.proc = nil
          started = false
        }
        if device != kAudioObjectUnknown {
          AudioHardwareDestroyAggregateDevice(device)
          device = kAudioObjectUnknown
        }
        if tap != kAudioObjectUnknown {
          AudioHardwareDestroyProcessTap(tap)
          tap = kAudioObjectUnknown
        }
        render = nil
      }

      deinit { close() }
    }
  }
#endif
