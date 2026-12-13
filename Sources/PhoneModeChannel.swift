#if DEBUG
  import Foundation

  @MainActor final class PhoneModeStreams: NSObject, @preconcurrency StreamDelegate {
    private let input: InputStream
    private let output: OutputStream
    private let validate: () throws -> Void
    private let wake: () -> Void
    private var exchange = PhoneModeExchange()
    private var active = false
    private var inputOpened = false
    private var outputOpened = false
    private var result: Result<Mode, Error>?
    var timeout: PhoneReadFailure {
      switch (inputOpened, outputOpened) {
      case (false, false): .opening
      case (false, true): .openingInput
      case (true, false): .openingOutput
      case (true, true): exchange.timeout
      }
    }

    var deadlineFailure: PhoneReadFailure {
      let reason = timeout
      if (reason == .silence || reason == .silentAfterRetry) && input.hasBytesAvailable {
        return .pendingInput
      }
      return reason
    }

    init(
      input: InputStream, output: OutputStream,
      validate: @escaping () throws -> Void, wake: @escaping () -> Void
    ) {
      self.input = input
      self.output = output
      self.validate = validate
      self.wake = wake
    }

    func open() {
      active = true
      for stream: Stream in [input, output] {
        stream.delegate = self
        stream.schedule(in: .main, forMode: .common)
        stream.open()
      }
    }

    func close() {
      active = false
      for stream: Stream in [input, output] {
        stream.delegate = nil
        stream.close()
        stream.remove(from: .main, forMode: .common)
      }
    }

    func checkedResult(at now: ContinuousClock.Instant = .now) throws -> Mode? {
      try validate()
      if active, result == nil, timeout == .silence,
        !input.hasBytesAvailable, output.hasSpaceAvailable
      {
        do {
          try exchange.retrySilentQuery(at: now) { output.write($0, maxLength: $0.count) }
        } catch {
          throw PhoneReadFailure.stream
        }
      }
      return try result?.get()
    }

    func stream(_ stream: Stream, handle event: Stream.Event) {
      guard active, result == nil, stream === input || stream === output else { return }
      do {
        try validate()
        if event.contains(.errorOccurred) || event.contains(.endEncountered) {
          throw PhoneReadFailure.stream
        }
        if event.contains(.openCompleted) {
          if stream === input { inputOpened = true }
          if stream === output { outputOpened = true }
        }
        if stream === input && event.contains(.hasBytesAvailable) {
          var buffer = [UInt8](repeating: 0, count: 1024)
          let size = input.read(&buffer, maxLength: buffer.count)
          guard size > 0 else { throw PhoneReadFailure.stream }
          do {
            try exchange.receive(buffer.prefix(size))
          } catch ClipFailure.inconsistent {
            throw PhoneReadFailure.changed
          } catch {
            throw PhoneReadFailure.invalidReply(exchange.replies)
          }
        }
        guard inputOpened && outputOpened else { return }
        do {
          try exchange.flush { bytes in
            output.hasSpaceAvailable ? output.write(bytes, maxLength: bytes.count) : 0
          }
        } catch {
          throw PhoneReadFailure.stream
        }
        guard let mode = exchange.mode else { return }
        result = .success(mode)
      } catch {
        result = .failure(error)
      }
      wake()
    }
  }
#endif

#if os(iOS) && DEBUG
  import ExternalAccessory
  import UIKit

  @MainActor enum PhoneModeChannel {
    private static let service = "jp.co.sony.songpal.mdr.link2"

    private static func accessory(_ manager: EAAccessoryManager) throws -> EAAccessory? {
      let connected = manager.connectedAccessories.filter(\.isConnected)
      let offers = connected.map {
        PhoneAccessory(model: $0.modelNumber, offersMode: $0.protocolStrings.contains(service))
      }
      do {
        return try PhoneAccessory.select(offers).map { connected[$0] }
      } catch ClipFailure.unsupported {
        throw PhoneReadFailure.identity
      }
    }

    static func read(route: String) async throws -> Mode {
      let deadline = ContinuousClock.now.advanced(by: .seconds(10))
      let manager = EAAccessoryManager.shared()
      let (events, wake) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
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
      var streams: PhoneModeStreams?
      defer {
        timer.cancel()
        for token in tokens { center.removeObserver(token) }
        manager.unregisterForLocalNotifications()
        streams?.close()
        wake.finish()
      }

      func validateRoute() throws {
        guard UIApplication.shared.applicationState == .active, SystemAudio.currentClipID() == route
        else { throw ClipFailure.disconnected }
      }

      for await _ in events {
        try Task.checkCancellation()
        try validateRoute()
        guard ContinuousClock.now < deadline else {
          if let streams { throw streams.deadlineFailure }
          throw ClipFailure.timeout
        }
        if let streams {
          if let mode = try streams.checkedResult() { return mode }
          continue
        }
        guard let device = try accessory(manager) else { continue }
        guard let session = EASession(accessory: device, forProtocol: service),
          let input = session.inputStream, let output = session.outputStream
        else { throw PhoneReadFailure.session }
        streams = PhoneModeStreams(
          input: input, output: output,
          validate: {
            try validateRoute()
            guard ContinuousClock.now < deadline, let bound = session.accessory, bound.isConnected,
              let current = try accessory(manager), current.connectionID == bound.connectionID
            else { throw PhoneReadFailure.lostAccessory }
          }, wake: { wake.yield(()) })
        streams?.open()
      }
      throw ClipFailure.disconnected
    }
  }
#endif
