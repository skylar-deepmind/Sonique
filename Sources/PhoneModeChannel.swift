#if os(iOS) && DEBUG
  import ExternalAccessory
  import Foundation

  private final class StreamSignals: NSObject, StreamDelegate {
    let wake = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))

    func stream(_ stream: Stream, handle event: Stream.Event) {
      if event == .errorOccurred || event == .endEncountered {
        wake.continuation.finish()
      } else {
        wake.continuation.yield(())
      }
    }
  }

  @MainActor enum PhoneModeChannel {
    private static let service = "jp.co.sony.songpal.mdr.link2"

    private static func accessory(_ manager: EAAccessoryManager) throws -> EAAccessory? {
      let connected = manager.connectedAccessories.filter(\.isConnected)
      let offers = connected.map {
        PhoneAccessory(model: $0.modelNumber, offersMode: $0.protocolStrings.contains(service))
      }
      return try PhoneAccessory.select(offers).map { connected[$0] }
    }

    static func read(route: String) async throws -> Mode {
      let deadline = ContinuousClock.now.advanced(by: .seconds(10))
      let manager = EAAccessoryManager.shared()
      let signals = StreamSignals()
      let wake = signals.wake.continuation
      let center = NotificationCenter.default
      let names: [Notification.Name] = [.EAAccessoryDidConnect, .EAAccessoryDidDisconnect]
      let tokens = names.map { name in
        center.addObserver(forName: name, object: manager, queue: .main) { _ in
          wake.yield(())
        }
      }
      manager.registerForLocalNotifications()
      let timer = Task {
        while !Task.isCancelled {
          wake.yield(())
          try await Task.sleep(for: .milliseconds(200))
        }
      }
      var session: EASession?
      defer {
        timer.cancel()
        for token in tokens { center.removeObserver(token) }
        manager.unregisterForLocalNotifications()
        session?.inputStream?.delegate = nil
        session?.outputStream?.delegate = nil
        session?.inputStream?.close()
        session?.outputStream?.close()
        session?.inputStream?.remove(from: .main, forMode: .common)
        session?.outputStream?.remove(from: .main, forMode: .common)
        wake.finish()
      }

      var exchange = PhoneModeExchange()
      var buffer = [UInt8](repeating: 0, count: 1024)
      for await _ in signals.wake.stream {
        try Task.checkCancellation()
        guard SystemAudio.currentClipID() == route else { throw ClipFailure.disconnected }
        guard ContinuousClock.now < deadline else {
          throw session == nil ? ClipFailure.timeout : ClipFailure.readbackTimeout
        }
        guard let device = try accessory(manager) else {
          if session != nil { throw ClipFailure.disconnected }
          continue
        }
        if session == nil {
          guard let opened = EASession(accessory: device, forProtocol: service),
            let input = opened.inputStream, let output = opened.outputStream
          else { throw ClipFailure.unsupported }
          session = opened
          for stream: Stream in [input, output] {
            stream.delegate = signals
            stream.schedule(in: .main, forMode: .common)
            stream.open()
          }
          continue
        }
        guard let session, let bound = session.accessory, bound.isConnected,
          bound.connectionID == device.connectionID,
          let input = session.inputStream, let output = session.outputStream
        else { throw ClipFailure.disconnected }
        if input.hasBytesAvailable {
          let size = input.read(&buffer, maxLength: buffer.count)
          guard size > 0 else { throw ClipFailure.disconnected }
          try exchange.receive(buffer.prefix(size))
          if input.hasBytesAvailable { wake.yield(()) }
        }
        try exchange.flush { bytes in
          output.hasSpaceAvailable ? output.write(bytes, maxLength: bytes.count) : 0
        }
        if let mode = exchange.mode {
          try Task.checkCancellation()
          guard bound.isConnected, SystemAudio.currentClipID() == route,
            ContinuousClock.now < deadline
          else { throw ClipFailure.disconnected }
          return mode
        }
      }
      throw ClipFailure.disconnected
    }
  }
#endif
