#if DEBUG
  import Foundation

  @MainActor final class PhoneModeStreams: NSObject, @preconcurrency StreamDelegate {
    private let input: InputStream
    private let output: OutputStream
    private var deadline: ContinuousClock.Instant
    private let validate: () throws -> Void
    private var wake: () -> Void
    private var change: PhoneModeChange?
    private var idle = false
    private var timing: PhoneReadTiming?
    private var exchange: PhoneModeExchange
    private var active = false
    private var inputOpened = false
    private var outputOpened = false
    private var result: Result<ClipReading, Error>?
    private var optionalRead: (until: ContinuousClock.Instant, verified: ClipReading)?
    var ears: EarLevels? { exchange.ears }
    var canRetain: Bool { active && optionalRead == nil }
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
      switch reason {
      case .silence, .earlyInput, .mixedInput, .otherFrames, .acknowledged, .incomplete:
        return input.hasBytesAvailable ? .pendingInput : reason
      case .noReply(let count, _) where input.hasBytesAvailable: return .noReply(count, .pending)
      default: return reason
      }
    }

    init(
      input: InputStream, output: OutputStream, change: PhoneModeChange? = nil,
      deadline: ContinuousClock.Instant = .now.advanced(by: .seconds(10)),
      validate: @escaping () throws -> Void, wake: @escaping () -> Void
    ) {
      self.input = input
      self.output = output
      self.deadline = deadline
      self.change = change
      exchange = PhoneModeExchange(change: change)
      self.validate = validate
      self.wake = wake
    }

    var nextSequence: UInt8 { exchange.nextSequence }

    func open(recoveringWith sequence: UInt8? = nil, timing: PhoneReadTiming? = nil) {
      self.timing = timing
      guard !active else {
        // A retained session has already flushed the new query during resume.
        timing?.record(.reused)
        if let sent = exchange.submittedAt { timing?.record(.sent, at: sent) }
        return
      }
      if let sequence, change == nil {
        exchange = PhoneModeExchange(firstSequence: sequence)
      }
      active = true
      for stream: Stream in [input, output] {
        stream.delegate = self
        stream.schedule(in: .main, forMode: .common)
        stream.open()
      }
    }

    func close() {
      active = false
      timing = nil
      idle = false
      change = nil
      wake = {}
      for stream: Stream in [input, output] {
        stream.delegate = nil
        stream.close()
        stream.remove(from: .main, forMode: .common)
      }
    }

    func hold(until expiry: ContinuousClock.Instant, invalidate: @escaping () -> Void) {
      idle = true
      timing = nil
      change = nil
      deadline = expiry
      wake = invalidate
    }

    func resume(
      change: PhoneModeChange?, deadline: ContinuousClock.Instant, wake: @escaping () -> Void
    ) throws {
      guard active, idle, case .success = result, change?.cancelled != true else {
        throw PhoneReadFailure.lostAccessory
      }
      try validate()
      try exchange.continueSession(change: change)
      self.deadline = deadline
      self.change = change
      self.wake = wake
      result = nil
      idle = false
      try flush()
    }

    func checkedResult(at now: ContinuousClock.Instant = .now) throws -> ClipReading? {
      try validate()
      // An unanswered optional read must not consume the mode deadline or leave
      // a partially submitted frame in a reusable session.
      if let optionalRead, result == nil, now >= optionalRead.until, !input.hasBytesAvailable {
        close()
        return optionalRead.verified
      }
      if active, result == nil, !input.hasBytesAvailable {
        if exchange.beginReadback(at: now) {
          try flush()
        } else if change == nil, !idle, inputOpened, outputOpened, now < deadline,
          exchange.replies > 0, exchange.queuedBytes > 0, output.hasSpaceAvailable
        {
          // A writable callback may not have arrived yet. Only drain the unsent suffix.
          try Task.checkCancellation()
          guard ContinuousClock.now < deadline else { return nil }
          let before = exchange.queuedBytes
          do { try flush() } catch { throw PhoneReadFailure.stream }
          if exchange.queuedBytes < before { timing?.record(.resumed) }
          if let reading = exchange.reading { result = .success(reading) }
        }
      }
      guard let verified = try result?.get() else { return nil }
      optionalRead = nil
      if !idle, !input.hasBytesAvailable, now.duration(to: deadline) >= .seconds(2),
        exchange.requestLevels()
      {
        optionalRead = (now.advanced(by: .seconds(1)), verified)
        result = nil
        try flush()
        return nil
      }
      return verified
    }

    private func flush() throws {
      let pending = exchange.queryPending
      defer {
        if exchange.commandStarted {
          change?.failure = exchange.acknowledgedChange ? .verifyingChange : .unconfirmed
        }
      }
      try exchange.flush(deadline: deadline) { bytes in
        output.hasSpaceAvailable ? output.write(bytes, maxLength: bytes.count) : 0
      }
      if let sent = exchange.submittedAt { timing?.record(.sent, at: sent) }
      if !exchange.askedForLevels, pending, !exchange.queryPending, exchange.replies > 0,
        let sent = exchange.lastQueryAt
      {
        timing?.submitted(exchange.replies + 1, at: sent)
      }
    }

    func repeatAcknowledgedVersion(at now: ContinuousClock.Instant) throws -> Bool {
      // The headset acknowledged the GET, so advance only the transmit sequence.
      // Never retry any part of a mode change, or discard pending input.
      guard active, !idle, change == nil, result == nil,
        let sent = exchange.submittedAt, sent.duration(to: now) >= .seconds(3),
        exchange.queuedBytes == 0, !input.hasBytesAvailable, output.hasSpaceAvailable,
        timeout == .mixedInput || timeout == .acknowledged
      else { return false }
      try Task.checkCancellation()
      try validate()
      exchange = PhoneModeExchange(firstSequence: exchange.nextSequence)
      try flush()
      return true
    }

    func silent(at now: ContinuousClock.Instant) -> Bool {
      guard active, result == nil, let submitted = exchange.submittedAt,
        submitted.duration(to: now) >= .seconds(3)
      else { return false }
      let reason = deadlineFailure
      if reason == .pendingInput { timing?.record(.pending, at: now) }
      return reason == .silence
    }

    func stream(_ stream: Stream, handle event: Stream.Event) {
      guard active, idle || result == nil, stream === input || stream === output else { return }
      do {
        guard change?.cancelled != true, ContinuousClock.now < deadline else {
          throw PhoneReadFailure.lostAccessory
        }
        try validate()
        if event.contains(.errorOccurred) || event.contains(.endEncountered) {
          throw PhoneReadFailure.stream
        }
        if event.contains(.openCompleted) {
          if stream === input {
            inputOpened = true
            timing?.record(.input)
          }
          if stream === output {
            outputOpened = true
            timing?.record(.output)
          }
        }
        if stream === output && event.contains(.hasSpaceAvailable) { timing?.record(.writable) }
        if stream === input && event.contains(.hasBytesAvailable) {
          var buffer = [UInt8](repeating: 0, count: 1024)
          let size = input.read(&buffer, maxLength: buffer.count)
          guard size > 0 else { throw PhoneReadFailure.stream }
          timing?.record(.received)
          do {
            if idle {
              try exchange.receiveWhileIdle(buffer.prefix(size))
            } else {
              let previous = exchange.replies
              try exchange.receive(buffer.prefix(size))
              if exchange.replies > previous { timing?.validated(exchange.replies) }
            }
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
        guard !idle, let reading = exchange.reading else { return }
        result = .success(reading)
      } catch {
        result = .failure(error)
      }
      wake()
    }
  }

  @MainActor final class PhoneModeStandby {
    private var held:
      (route: String, id: Int, streams: PhoneModeStreams, expiry: ContinuousClock.Instant)?
    private var timer: Task<Void, Never>?

    func release() {
      timer?.cancel()
      timer = nil
      held?.streams.close()
      held = nil
    }

    func keep(
      _ streams: PhoneModeStreams, route: String, id: Int,
      until expiry: ContinuousClock.Instant = .now.advanced(by: .seconds(60))
    ) {
      release()
      held = (route, id, streams, expiry)
      streams.hold(until: expiry) { [weak self] in self?.release() }
      timer = Task { [weak self] in
        do { try await Task.sleep(until: expiry, clock: .continuous) } catch { return }
        guard !Task.isCancelled else { return }
        self?.release()
      }
    }

    func take(
      route: String, id: Int, change: PhoneModeChange?, deadline: ContinuousClock.Instant,
      wake: @escaping () -> Void
    ) throws -> PhoneModeStreams? {
      guard let held else { return nil }
      guard held.expiry > .now, held.route == route, held.id == id else {
        release()
        return nil
      }
      timer?.cancel()
      timer = nil
      self.held = nil
      do {
        try held.streams.resume(change: change, deadline: deadline, wake: wake)
        return held.streams
      } catch {
        held.streams.close()
        throw error
      }
    }
  }

  @MainActor final class PhoneModeAttempt {
    static let pollInterval: Duration = .milliseconds(200)
    private let deadline: ContinuousClock.Instant
    private let change: PhoneModeChange?
    private let timing: PhoneReadTiming?
    private var connection: Int?
    private var waitingForService = false
    private var confirmAt: ContinuousClock.Instant?
    private var streams: PhoneModeStreams?
    private var reopenAt: ContinuousClock.Instant?
    private var recoverySequence: UInt8?
    private var repeatedVersion = false
    private var closed = false
    private(set) var reopened = false

    init(
      deadline: ContinuousClock.Instant, change: PhoneModeChange? = nil,
      timing: PhoneReadTiming? = nil
    ) {
      self.timing = change == nil ? timing : nil
      self.deadline = deadline
      self.change = change
    }

    func close() {
      closed = true
      streams?.close()
      streams = nil
    }

    var ears: EarLevels? { streams?.ears }

    func keepSession(in standby: PhoneModeStandby, route: String) {
      guard let streams, streams.canRetain, let connection else { return }
      standby.keep(streams, route: route, id: connection)
      self.streams = nil
      closed = true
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
        if case .noReply(let count, let input) = failure {
          timing?.timedOut(count + 1, input: input)
        }
        throw reopened && failure == .silence ? PhoneReadFailure.silentAfterReopen : failure
      }
      guard let connectionID else {
        guard streams == nil, reopenAt == nil else { throw PhoneReadFailure.lostAccessory }
        waitingForService = true
        confirmAt = nil
        return nil
      }
      if let connection, connection != connectionID { throw PhoneReadFailure.lostAccessory }
      timing?.record(.accessory, at: now)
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
        if let reading = try streams.checkedResult(at: now) {
          timing?.record(.verified, at: now)
          return reading
        }
        guard change == nil, !reopened, !repeatedVersion else { return nil }
        guard now.duration(to: deadline) >= .seconds(4) else {
          timing?.record(.budget, at: now)
          return nil
        }
        timing?.checkedRecovery(at: now)
        if try streams.repeatAcknowledgedVersion(at: now) {
          repeatedVersion = true
          timing?.record(.versionRetry, at: now)
        } else if streams.silent(at: now) {
          timing?.record(.retry, at: now)
          // Try the other starting bit only for the first GET on a fresh read-only session.
          recoverySequence = streams.nextSequence
          streams.close()
          self.streams = nil
          reopenAt = now.advanced(by: .milliseconds(800))
        }
        return nil
      }
      if let reopenAt, now < reopenAt { return nil }
      do {
        timing?.record(.opening, at: now)
        streams = try makeStreams()
      } catch PhoneReadFailure.session where reopenAt != nil {
        throw PhoneReadFailure.reopenFailed
      }
      reopened = reopenAt != nil
      reopenAt = nil
      streams?.open(recoveringWith: recoverySequence, timing: timing)
      return nil
    }
  }
#endif

#if os(iOS) && DEBUG
  import ExternalAccessory
  import UIKit

  @MainActor enum PhoneModeChannel {
    private static let service = "jp.co.sony.songpal.mdr.link2"
    private static let standby = PhoneModeStandby()

    static func release() { standby.release() }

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
      let start = ContinuousClock.now
      let deadline = start.advanced(by: .seconds(10))
      let timing = change == nil ? PhoneReadTiming(start: start, deadline: deadline) : nil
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
      let attempt = PhoneModeAttempt(deadline: deadline, change: change, timing: timing)
      defer {
        let summary = timing?.report()
        timer.cancel()
        for token in tokens { center.removeObserver(token) }
        manager.unregisterForLocalNotifications()
        attempt.close()
        wake.finish()
        if let summary {
          try? FileHandle.standardOutput.write(contentsOf: Data((summary + "\n").utf8))
        }
      }

      func validateRoute() throws {
        guard UIApplication.shared.applicationState == .active,
          SystemAudio.currentClipID() == route
        else { throw ClipFailure.disconnected }
      }

      for await _ in events {
        try Task.checkCancellation()
        try validateRoute()
        let device = try accessory(manager)
        let reading = try attempt.poll(at: .now, connectionID: device?.connectionID) {
          guard let device else { throw PhoneReadFailure.lostAccessory }
          if let streams = try standby.take(
            route: route, id: device.connectionID, change: change, deadline: deadline,
            wake: { wake.yield(()) })
          {
            return streams
          }
          guard let session = EASession(accessory: device, forProtocol: service),
            let input = session.inputStream, let output = session.outputStream
          else { throw PhoneReadFailure.session }
          return PhoneModeStreams(
            input: input, output: output, change: change, deadline: deadline,
            validate: {
              try validateRoute()
              guard let bound = session.accessory,
                bound.isConnected, let current = try accessory(manager),
                current.connectionID == bound.connectionID
              else { throw PhoneReadFailure.lostAccessory }
            }, wake: { wake.yield(()) })
        }
        if let reading, let device {
          try Task.checkCancellation()
          let ears = attempt.ears
          attempt.keepSession(in: standby, route: route)
          return PhoneModeSnapshot(
            reading: reading, connectionID: device.connectionID, reopened: attempt.reopened,
            ears: ears)
        }
      }
      throw ClipFailure.disconnected
    }
  }
#endif
