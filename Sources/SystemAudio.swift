#if os(macOS)
  import AudioToolbox
  import CoreAudio
  import Foundation

  enum SystemAudio {
    private static let system = AudioObjectID(kAudioObjectSystemObject)
    private enum ReadError: Error { case unavailable }

    private static func address(
      _ selector: AudioObjectPropertySelector,
      scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    )
      -> AudioObjectPropertyAddress
    {
      AudioObjectPropertyAddress(
        mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func size(_ id: AudioObjectID, _ property: AudioObjectPropertyAddress) throws
      -> UInt32
    {
      var property = property
      var count: UInt32 = 0
      guard AudioObjectGetPropertyDataSize(id, &property, 0, nil, &count) == noErr else {
        throw ReadError.unavailable
      }
      return count
    }

    private static func number(
      _ id: AudioObjectID, _ selector: AudioObjectPropertySelector,
      scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) throws
      -> UInt32
    {
      var property = address(selector, scope: scope)
      var value: UInt32 = 0
      var bytes = UInt32(MemoryLayout.size(ofValue: value))
      guard AudioObjectGetPropertyData(id, &property, 0, nil, &bytes, &value) == noErr else {
        throw ReadError.unavailable
      }
      return value
    }

    static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) throws
      -> String
    {
      var property = address(selector)
      var value: Unmanaged<CFString>?
      var bytes = UInt32(MemoryLayout.size(ofValue: value))
      guard AudioObjectGetPropertyData(id, &property, 0, nil, &bytes, &value) == noErr, let value
      else {
        throw ReadError.unavailable
      }
      return value.takeRetainedValue() as String
    }

    static func read() throws -> [Output] {
      var property = address(kAudioHardwarePropertyDevices)
      var bytes = try size(system, property)
      guard bytes > 0 else { return [] }
      let stride = MemoryLayout<AudioObjectID>.stride
      guard Int(bytes).isMultiple(of: stride) else { throw ReadError.unavailable }
      var devices = [AudioObjectID](repeating: 0, count: Int(bytes) / stride)
      let status = devices.withUnsafeMutableBytes { buffer in
        AudioObjectGetPropertyData(system, &property, 0, nil, &bytes, buffer.baseAddress!)
      }
      guard status == noErr else { throw ReadError.unavailable }
      let current = try number(system, kAudioHardwarePropertyDefaultOutputDevice)
      return try devices.prefix(Int(bytes) / stride).compactMap { id in
        let output = kAudioDevicePropertyScopeOutput
        let streamBytes = try size(id, address(kAudioDevicePropertyStreams, scope: output))
        guard streamBytes > 0,
          try number(id, kAudioDevicePropertyDeviceIsAlive) != 0
        else { return nil }
        let transport = try number(id, kAudioDevicePropertyTransportType)
        let wireless =
          transport == kAudioDeviceTransportTypeBluetooth
          || transport == kAudioDeviceTransportTypeBluetoothLE
        let selectable =
          (try? number(id, kAudioDevicePropertyDeviceCanBeDefaultDevice, scope: output)) == 1
        let name = try string(id, kAudioObjectPropertyName)
        var terminal: UInt32?
        if streamBytes == MemoryLayout<AudioStreamID>.size,
          let stream = try? number(id, kAudioDevicePropertyStreams, scope: output)
        {
          terminal = try? number(stream, kAudioStreamPropertyTerminalType)
        }
        return Output(
          name: name, bluetooth: wireless,
          current: id == current,
          routeID: id, selectable: selectable,
          kind: OutputKind(transport: transport, terminal: terminal, name: name))
      }
    }

    static func volume(_ id: UInt32) throws -> OutputVolume {
      var property = address(
        kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        scope: kAudioDevicePropertyScopeOutput)
      var scalar: Float32 = 0
      var bytes = UInt32(MemoryLayout.size(ofValue: scalar))
      var writable = DarwinBoolean(false)
      guard AudioObjectIsPropertySettable(id, &property, &writable) == noErr, writable.boolValue,
        AudioObjectGetPropertyData(id, &property, 0, nil, &bytes, &scalar) == noErr,
        (0...1).contains(scalar)
      else { throw ReadError.unavailable }
      let mute = try? number(id, kAudioDevicePropertyMute, scope: kAudioDevicePropertyScopeOutput)
      return OutputVolume(level: Double(scalar), muted: mute.map { $0 != 0 })
    }

    static func setVolume(_ id: UInt32, _ action: VolumeAction) throws {
      let selector: AudioObjectPropertySelector
      var value: UInt32
      switch action {
      case .level(let level):
        guard (0...1).contains(level) else { throw ReadError.unavailable }
        selector = kAudioHardwareServiceDeviceProperty_VirtualMainVolume
        value = Float32(level).bitPattern
      case .mute(let mute):
        selector = kAudioDevicePropertyMute
        value = mute ? 1 : 0
      }
      var property = address(selector, scope: kAudioDevicePropertyScopeOutput)
      guard try number(system, kAudioHardwarePropertyDefaultOutputDevice) == id,
        AudioObjectSetPropertyData(
          id, &property, 0, nil, UInt32(MemoryLayout.size(ofValue: value)), &value) == noErr
      else { throw ReadError.unavailable }
    }

    static func setDefault(_ id: AudioObjectID) throws {
      var property = address(kAudioHardwarePropertyDefaultOutputDevice)
      var writable = DarwinBoolean(false)
      var value = id
      guard AudioObjectIsPropertySettable(system, &property, &writable) == noErr,
        writable.boolValue,
        AudioObjectSetPropertyData(
          system, &property, 0, nil,
          UInt32(MemoryLayout.size(ofValue: value)), &value) == noErr
      else { throw ReadError.unavailable }
    }

    @MainActor static func observe(_ refresh: @MainActor () -> Void) async {
      let (events, continuation) = AsyncStream<Void>.makeStream(
        bufferingPolicy: .bufferingNewest(1))
      let listener: AudioObjectPropertyListenerBlock = { _, _ in continuation.yield(()) }
      let selectors = [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDevices]
      let registered = selectors.filter { selector in
        var property = address(selector)
        return AudioObjectAddPropertyListenerBlock(system, &property, .main, listener) == noErr
      }
      defer {
        for selector in registered {
          var property = address(selector)
          AudioObjectRemovePropertyListenerBlock(system, &property, .main, listener)
        }
      }
      refresh()
      if registered.count < selectors.count {
        // While the view is alive, recover from unavailable system listeners.
        while !Task.isCancelled {
          do { try await Task.sleep(for: .seconds(5)) } catch { return }
          refresh()
        }
      } else {
        for await _ in events { refresh() }
      }
    }
  }
#else
  import AVFAudio

  enum SystemAudio {
    private static func output(_ port: AVAudioSessionPortDescription) -> Output {
      let bluetooth: Set<AVAudioSession.Port> = [.bluetoothA2DP, .bluetoothLE, .bluetoothHFP]
      return Output(
        name: port.portType == .builtInSpeaker ? "iPhone 扬声器" : port.portName,
        bluetooth: bluetooth.contains(port.portType), current: true)
    }

    static func read() -> [Output] {
      AVAudioSession.sharedInstance().currentRoute.outputs.map(output)
    }

    #if DEBUG
      static func currentClipID() -> String? {
        let ports = AVAudioSession.sharedInstance().currentRoute.outputs
        guard ports.count == 1, let port = ports.first, output(port).matchesClip, !port.uid.isEmpty
        else { return nil }
        return port.uid
      }
    #endif

    @MainActor static func observe(_ refresh: @MainActor () -> Void) async {
      let events = NotificationCenter.default.notifications(
        named: AVAudioSession.routeChangeNotification)
      refresh()
      for await _ in events { refresh() }
    }
  }
#endif
