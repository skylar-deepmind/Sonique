#if DEBUG
  import Foundation

  @MainActor final class PhoneModeStreams: NSObject, @preconcurrency StreamDelegate {
    private let input: InputStream
    private let output: OutputStream
    private let deadline: ContinuousClock.Instant
    private let validate: () throws -> Void
    private let wake: () -> Void
    private var exchange: PhoneModeExchange
    private var active = false
    private var inputOpened = false
    private var outputOpened = false
    private var result: Result<ClipReading, Error>?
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
      if reason == .silence && input.hasBytesAvailable {
        return .pendingInput
      }
      return reason
    }

    init(
      input: InputStream, output: OutputStream, change: PhoneModeChange? = nil,
      deadline: ContinuousClock.Instant = .now.advanced(by: .seconds(10)),
      validate: @escaping () throws -> Void, wake: @escaping () -> Void
    ) {
      self.input = input
      self.output = output
      self.deadline = deadline
      exchange = PhoneModeExchange(change: change)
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

    func checkedResult(at now: ContinuousClock.Instant = .now) throws -> ClipReading? {
      try validate()
      if active, result == nil, !input.hasBytesAvailable, exchange.beginReadback(at: now) {
        try flush()
      }
      return try result?.get()
    }

    private func flush() throws {
      try exchange.flush(deadline: deadline) { bytes in
        output.hasSpaceAvailable ? output.write(bytes, maxLength: bytes.count) : 0
      }
    }

    func silent(at now: ContinuousClock.Instant) -> Bool {
      guard active, result == nil, let submitted = exchange.submittedAt,
        submitted.duration(to: now) >= .seconds(3)
      else { return false }
      return deadlineFailure == .silence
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
          try flush()
        } catch PhoneReadFailure.tooLate {
          throw PhoneReadFailure.tooLate
        } catch {
          throw PhoneReadFailure.stream
        }
        guard let reading = exchange.reading else { return }
        result = .success(reading)
      } catch {
        result = .failure(error)
      }
      wake()
    }
  }

  @MainActor final class PhoneModeAttempt {
    static let pollInterval: Duration = .milliseconds(200)
    private let deadline: ContinuousClock.Instant
    private let change: PhoneModeChange?
    private var connection: Int?
    private var waitingForService = false
    private var confirmAt: ContinuousClock.Instant?
    private var streams: PhoneModeStreams?
    private var reopenAt: ContinuousClock.Instant?
    private var closed = false
    private(set) var reopened = false

    init(deadline: ContinuousClock.Instant, change: PhoneModeChange? = nil) {
      self.deadline = deadline
      self.change = change
    }

    func close() {
      closed = true
      streams?.close()
      streams = nil
    }

    func poll(
      at now: ContinuousClock.Instant, connectionID: Int?,
      makeStreams: () throws -> PhoneModeStreams
    ) throws -> ClipReading? {
      try Task.checkCancellation()
      guard !closed else { throw ClipFailure.disconnected }
      if let change {
        guard !change.cancelled, change.previous.connectionID == connectionID else {
          throw PhoneReadFailure.lostAccessory
        }
      }
      guard now < deadline else {
        guard let streams else {
          if reopenAt != nil { throw PhoneReadFailure.reopenFailed }
          throw ClipFailure.timeout
        }
        let failure = streams.deadlineFailure
        throw reopened && failure == .silence ? PhoneReadFailure.silentAfterReopen : failure
      }
      guard let connectionID else {
        guard streams == nil, reopenAt == nil else { throw PhoneReadFailure.lostAccessory }
        waitingForService = true
        confirmAt = nil
        return nil
      }
      if let connection, connection != connectionID { throw PhoneReadFailure.lostAccessory }
      connection = connectionID
      if waitingForService {
        guard let confirmAt else {
          self.confirmAt = now.advanced(by: Self.pollInterval)
          return nil
        }
        guard now >= confirmAt else { return nil }
        waitingForService = false
      }
      if let streams {
        if let reading = try streams.checkedResult(at: now) { return reading }
        if change == nil, !reopened, now.duration(to: deadline) >= .seconds(4),
          streams.silent(at: now)
        {
          streams.close()
          self.streams = nil
          reopenAt = now.advanced(by: .milliseconds(800))
        }
        return nil
      }
      if let reopenAt, now < reopenAt { return nil }
      do {
        streams = try makeStreams()
      } catch PhoneReadFailure.session where reopenAt != nil {
        throw PhoneReadFailure.reopenFailed
      }
      reopened = reopenAt != nil
      reopenAt = nil
      streams?.open()
      return nil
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

    static func exchange(route: String, change: PhoneModeChange?) async throws -> PhoneModeSnapshot
    {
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
          try await Task.sleep(for: PhoneModeAttempt.pollInterval)
        }
      }
      let attempt = PhoneModeAttempt(deadline: deadline, change: change)
      defer {
        timer.cancel()
        for token in tokens { center.removeObserver(token) }
        manager.unregisterForLocalNotifications()
        attempt.close()
        wake.finish()
      }

      func validateRoute() throws {
        guard change?.cancelled != true, UIApplication.shared.applicationState == .active,
          SystemAudio.currentClipID() == route
        else { throw ClipFailure.disconnected }
      }

      for await _ in events {
        try Task.checkCancellation()
        try validateRoute()
        let device = try accessory(manager)
        let reading = try attempt.poll(at: .now, connectionID: device?.connectionID) {
          guard let device, let session = EASession(accessory: device, forProtocol: service),
            let input = session.inputStream, let output = session.outputStream
          else { throw PhoneReadFailure.session }
          return PhoneModeStreams(
            input: input, output: output, change: change, deadline: deadline,
            validate: {
              try validateRoute()
              guard ContinuousClock.now < deadline, let bound = session.accessory,
                bound.isConnected, let current = try accessory(manager),
                current.connectionID == bound.connectionID
              else { throw PhoneReadFailure.lostAccessory }
            }, wake: { wake.yield(()) })
        }
        if let reading, let device {
          return PhoneModeSnapshot(
            reading: reading, connectionID: device.connectionID, reopened: attempt.reopened)
        }
      }
      throw ClipFailure.disconnected
    }
  }
#endif
