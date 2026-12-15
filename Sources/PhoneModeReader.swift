#if DEBUG
  import Foundation
  import Observation

  enum PhoneReplyInput: String {
    case silent, acknowledgement, other, incomplete, pending

    var message: String {
      switch self {
      case .silent: "未再收到数据"
      case .acknowledgement: "只收到通信确认"
      case .other: "收到的消息不匹配"
      case .incomplete: "收到的数据不完整"
      case .pending: "仍有数据未处理"
      }
    }
  }

  enum PhoneReadFailure: Error, Equatable {
    case identity, session, lostAccessory, stream, notSent, finalAck
    case opening, openingInput, openingOutput, pendingInput
    case silence, silentAfterReopen, reopenFailed, acknowledged, incomplete, otherFrames
    case earlyInput, mixedInput
    case pendingQuery(Int)
    case noReply(Int, PhoneReplyInput = .silent)
    case invalidReply(Int)
    case changed, unconfirmed, tooLate, beforeChange, verifyingChange

    var message: String {
      switch self {
      case .identity: "无法核对耳机型号，已停止读取。"
      case .session: "已找到耳机，但无法打开音效服务。"
      case .opening: "音效通信尚未就绪，未发送查询。"
      case .openingInput: "接收通道尚未就绪，未发送查询。"
      case .openingOutput: "发送通道尚未就绪，未发送查询。"
      case .pendingInput: "接收通道有待处理的数据，读取超时。"
      case .lostAccessory: "读取时音效服务已断开，请重试。"
      case .stream: "音效通信中断，请重试。"
      case .notSent: "已打开音效服务，但查询未能发出。"
      case .finalAck: "未能完成最后确认，请重试。"
      case .silence: "已提交查询，未收到任何数据。"
      case .silentAfterReopen: "已重新打开音效服务，仍未收到数据。"
      case .reopenFailed: "未能重新打开音效服务，请稍后重试。"
      case .acknowledged: "只收到通信确认，未收到版本回复。"
      case .incomplete: "收到数据，但未能读出完整回复。"
      case .otherFrames: "收到其他消息，未收到版本回复。"
      case .earlyInput: "查询发完前收到过数据，之后未收到版本回复。"
      case .mixedInput: "收到通信确认和其他消息，未收到版本回复。"
      case .pendingQuery(let count): "已核对 \(count)/7 项，第 \(count + 1) 项查询未能完整发出。"
      case .noReply(let count, let input):
        "已核对 \(count)/7 项，第 \(count + 1) 项超时，\(input.message)。"
      case .invalidReply(let count): "耳机回复未通过校验，已核对 \(count)/7 项。"
      case .changed: "读取时音效状态不一致，请重试。"
      case .unconfirmed: "未能确认切换，耳机音效可能已变化。请重新读取。"
      case .tooLate: "读取耗时过长，未发送切换指令。请重新读取。"
      case .beforeChange: "切换前未能核对耳机状态，未发送切换指令。请重新读取。"
      case .verifyingChange: "耳机已回应切换指令，但未能核对最终音效。请重新读取。"
      }
    }
  }

  struct PhoneModeSnapshot {
    let reading: ClipReading
    let connectionID: Int
    let reopened: Bool
    var ears: EarLevels?

    var status: HeadsetRead {
      reading.firmware == ClipTransaction.supportedFirmware
        ? .result(reading.mode) : .readOnly(reading.mode)
    }
  }

  @MainActor final class PhoneModeChange {
    let previous: PhoneModeSnapshot
    let target: Mode
    private(set) var cancelled = false
    var failure: PhoneReadFailure = .beforeChange

    init(previous: PhoneModeSnapshot, target: Mode) {
      self.previous = previous
      self.target = target
    }

    func cancel() { cancelled = true }

    func matches(_ snapshot: PhoneModeSnapshot) -> Bool {
      !cancelled && !snapshot.reopened && snapshot.connectionID == previous.connectionID
        && snapshot.reading.firmware == ClipTransaction.supportedFirmware
        && snapshot.reading.distance == previous.reading.distance && snapshot.reading.mode == target
    }
  }

  @MainActor @Observable final class PhoneModeReader {
    private(set) var status: HeadsetRead = .idle
    private let route: @MainActor () -> String?
    typealias Query = @MainActor (String, PhoneModeChange?) async throws -> PhoneModeSnapshot
    private let query: Query
    private let releaseSession: @MainActor () -> Void
    private var previous: PhoneModeSnapshot?
    private(set) var ears: EarLevels?
    private var change: PhoneModeChange?
    private var binding: String?
    @ObservationIgnored private var request: Task<Void, Never>?
    private var launchReadPending: Bool

    init(
      readOnLaunch: Bool = false,
      route: @escaping @MainActor () -> String?,
      releaseSession: @escaping @MainActor () -> Void = {},
      query: @escaping Query
    ) {
      self.route = route
      self.releaseSession = releaseSession
      self.query = query
      launchReadPending = readOnLaunch
    }

    func readOnFirstActivation() {
      guard launchReadPending else { return }
      launchReadPending = false
      read(report: true)
    }

    func refresh(active: Bool) {
      let current = active ? route() : nil
      guard binding != current else { return }
      if binding != nil { releaseSession() }
      change?.cancel()
      change = nil
      previous = nil
      request?.cancel()
      request = nil
      ears = nil
      binding = current
      status = .idle
    }

    private func reportLaunch(_ text: String) {
      try? FileHandle.standardOutput.write(contentsOf: Data("Sonique mode: \(text)\n".utf8))
    }

    func read(report: Bool = false) {
      perform(nil, report: report)
    }

    func select(_ target: Mode) {
      guard let previous, status.canChange, previous.reading.mode != target else { return }
      perform(PhoneModeChange(previous: previous, target: target), report: false)
    }

    private func perform(_ operation: PhoneModeChange?, report: Bool) {
      guard let binding, binding == route() else {
        if report { reportLaunch("no current route") }
        refresh(active: false)
        return
      }
      guard request == nil else { return }
      if operation == nil { ears = nil }
      change = operation
      previous = nil
      status = operation.map { .switching($0.target) } ?? .loading
      request = Task { [weak self, query] in
        guard !Task.isCancelled else { return }
        let started = ContinuousClock.now
        let result: HeadsetRead
        var verified: PhoneModeSnapshot?
        do {
          let snapshot = try await query(binding, operation)
          if let operation, !operation.matches(snapshot) {
            operation.failure = .unconfirmed
            throw ClipFailure.inconsistent
          }
          result = snapshot.status
          verified = snapshot
        } catch PhoneReadFailure.tooLate {
          result = .failure(PhoneReadFailure.tooLate.message)
        } catch _ where operation != nil {
          result = .failure((operation?.failure ?? .unconfirmed).message)
        } catch ClipFailure.ambiguous {
          result = .failure("无法确认耳机，请只连接一副 Clip。")
        } catch ClipFailure.timeout {
          result = .failure("未找到音效服务。若耳机还连着其他设备，可断开那边的连接后重试。")
        } catch let failure as PhoneReadFailure {
          result = .failure(failure.message)
        } catch {
          result = .failure("未能确认耳机音效，请稍后重试。")
        }
        guard let self, !Task.isCancelled else { return }
        self.request = nil
        self.change = nil
        let current = self.route() == binding
        if !current || verified == nil { self.releaseSession() }
        if current, let ears = verified?.ears { self.ears = ears }
        self.previous = current ? verified : nil
        self.status = current ? result : .idle
        if report {
          let elapsed = started.duration(to: .now).components
          let milliseconds = elapsed.seconds * 1000 + elapsed.attoseconds / 1_000_000_000_000_000
          let prefix = "\(milliseconds) ms · "
          switch self.status {
          case .result(let mode), .readOnly(let mode):
            self.reportLaunch(
              prefix + (verified?.reopened == true ? "reopened · " : "first · ") + mode.rawValue)
          case .failure(let message): self.reportLaunch(prefix + message)
          default: self.reportLaunch("expired")
          }
        }
      }
    }

    func waitUntilIdle() async { await request?.value }
  }

  struct PhoneAccessory {
    let model: String
    let offersMode: Bool

    static func select(_ connected: [Self]) throws -> Int? {
      let clips = connected.indices.filter {
        connected[$0].model.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "YY2999"
      }
      let services = connected.indices.filter { connected[$0].offersMode }
      guard clips.count <= 1, services.count <= 1 else { throw ClipFailure.ambiguous }
      guard let index = services.first else { return nil }
      guard index == clips.first else { throw ClipFailure.unsupported }
      return index
    }
  }

  struct PhoneModeExchange {
    private let readOnly: Bool
    private var decoder = MDRFrame.Decoder()
    private var transaction: ClipTransaction
    private var verifyAt: ContinuousClock.Instant?
    private var firstCommandOffset: Int?
    private(set) var commandStarted = false
    private var outbound: [UInt8]
    private var requestRemaining: Int
    private(set) var replies = 0
    private var receivedBytes = false
    private var receivedAck = false
    private var receivedOther = false
    private var earlyInput = false
    private var framePredatesRequest = false
    private(set) var submittedAt: ContinuousClock.Instant?
    private(set) var lastQueryAt: ContinuousClock.Instant?

    init(change: PhoneModeChange? = nil, firstSequence: UInt8 = 0) {
      readOnly = change == nil
      transaction = ClipTransaction(
        target: change?.target, expected: change?.previous.reading, firstSequence: firstSequence)
      outbound = transaction.start.encoded
      requestRemaining = outbound.count
    }

    private(set) var ears: EarLevels?
    private(set) var askedForLevels = false
    private var waitingForLevels = false
    var reading: ClipReading? { outbound.isEmpty && !waitingForLevels ? transaction.reading : nil }

    // Only after completing a read-only snapshot and flushing its last acknowledgement.
    mutating func requestLevels() -> Bool {
      guard readOnly, !askedForLevels, transaction.supportsEarLevels,
        reading?.firmware == ClipTransaction.supportedFirmware, !decoder.hasPartialFrame
      else { return false }
      askedForLevels = true
      waitingForLevels = true
      outbound =
        MDRFrame(table: 12, sequence: transaction.nextSequence, payload: [0x22, 9]).encoded
      requestRemaining = outbound.count
      return true
    }

    private mutating func acceptLevelFrame(_ frame: MDRFrame) throws {
      guard [12, 14].contains(frame.table) else { return }
      guard outbound.count < 4096 else { throw ClipFailure.malformed }
      outbound += MDRFrame(table: 1, sequence: frame.sequence ^ 1, payload: []).encoded
      guard frame.table == 12 else { return }
      if frame.payload.first == 0xe9 { throw ClipFailure.inconsistent }
      guard waitingForLevels, !queryPending, !framePredatesRequest,
        frame.payload.starts(with: [0x23, 9])
      else { return }
      waitingForLevels = false
      ears = EarLevels(frame.payload)
    }

    var mode: Mode? { reading?.mode }
    var queryPending: Bool { requestRemaining > 0 }
    var queuedBytes: Int { outbound.count }
    var nextSequence: UInt8 { transaction.nextSequence ^ (askedForLevels ? 1 : 0) }
    var acknowledgedChange: Bool { transaction.settling || transaction.timeout == .readbackTimeout }

    mutating func continueSession(change: PhoneModeChange?) throws {
      guard let prior = transaction.reading, change == nil || change?.previous.reading == prior
      else {
        throw ClipFailure.inconsistent
      }
      var next = Self(change: change, firstSequence: nextSequence)
      next.decoder = decoder
      next.outbound = outbound + next.outbound
      next.requestRemaining = next.outbound.count
      self = next
    }

    // Only acknowledge inbound messages between operations. Never issue a GET or SET here.
    mutating func receiveWhileIdle(_ bytes: ArraySlice<UInt8>) throws {
      for byte in bytes {
        guard let frame = try decoder.append(byte), [12, 14].contains(frame.table) else { continue }
        outbound += MDRFrame(table: 1, sequence: frame.sequence ^ 1, payload: []).encoded
        guard outbound.count <= 4096 else { throw ClipFailure.malformed }
      }
    }

    var timeout: PhoneReadFailure {
      if transaction.reading != nil { return .finalAck }
      if !transaction.sampling { return .unconfirmed }
      if queryPending { return replies == 0 ? .notSent : .pendingQuery(replies) }
      if replies > 0 {
        if !receivedBytes { return .noReply(replies) }
        if decoder.hasPartialFrame { return .noReply(replies, .incomplete) }
        if receivedOther { return .noReply(replies, .other) }
        return .noReply(replies, receivedAck ? .acknowledgement : .incomplete)
      }
      if decoder.hasPartialFrame && receivedBytes { return .incomplete }
      if receivedOther && receivedAck { return .mixedInput }
      if receivedOther { return .otherFrames }
      if receivedAck { return .acknowledged }
      if receivedBytes { return .incomplete }
      if earlyInput { return .earlyInput }
      return .silence
    }

    mutating func receive(_ bytes: ArraySlice<UInt8>) throws {
      if !bytes.isEmpty { receivedBytes = true }
      for byte in bytes {
        if byte == MDRFrame.startMarker { framePredatesRequest = false }
        guard let frame = try decoder.append(byte) else { continue }
        if askedForLevels {
          try acceptLevelFrame(frame)
          continue
        }
        guard transaction.reading == nil else { throw ClipFailure.inconsistent }
        let early = framePredatesRequest
        framePredatesRequest = false
        if frame.table == 1 && frame.payload.isEmpty
          && !early && frame.sequence == transaction.nextSequence
        {
          receivedAck = true
        } else {
          receivedOther = true
        }
        var candidate = transaction
        let response = try candidate.receive(frame)
        let sendsRequest = response.contains { $0.table == 12 }
        let advances =
          sendsRequest || candidate.reading != nil || (candidate.settling && !transaction.settling)
        if advances && requestRemaining > 0 { throw ClipFailure.inconsistent }
        if advances && early { throw ClipFailure.malformed }
        for reply in response {
          if transaction.sampling && !candidate.sampling && reply.table == 12 {
            firstCommandOffset = outbound.count
          }
          outbound += reply.encoded
        }
        guard outbound.count <= 4096 else { throw ClipFailure.malformed }
        if advances {
          if transaction.sampling { replies += 1 }
          if candidate.settling { verifyAt = .now.advanced(by: .milliseconds(300)) }
          transaction = candidate
          requestRemaining = sendsRequest ? outbound.count : 0
        }
      }
    }

    mutating func beginReadback(at now: ContinuousClock.Instant) -> Bool {
      guard let verifyAt, now >= verifyAt, transaction.settling, outbound.isEmpty else {
        return false
      }
      self.verifyAt = nil
      outbound = transaction.verify().encoded
      requestRemaining = outbound.count
      return true
    }

    mutating func flush(
      deadline: ContinuousClock.Instant? = nil, _ send: ([UInt8]) -> Int
    ) throws {
      while !outbound.isEmpty {
        if readOnly, let deadline, ContinuousClock.now >= deadline { return }
        if firstCommandOffset != nil, let deadline,
          ContinuousClock.now.duration(to: deadline) < .seconds(3)
        {
          throw PhoneReadFailure.tooLate
        }
        // Escaped payloads contain no raw terminator. Keep partial writes on the same frame.
        let bytes: [UInt8]
        if readOnly, let end = outbound.firstIndex(of: MDRFrame.terminator) {
          bytes = Array(outbound[...end])
        } else {
          bytes = outbound
        }
        let count = send(bytes)
        guard count >= 0, count <= bytes.count else { throw ClipFailure.disconnected }
        guard count > 0 else { return }
        if let offset = firstCommandOffset {
          if count > offset { commandStarted = true }
          firstCommandOffset = count > offset ? nil : offset - count
        }
        outbound.removeFirst(count)
        if requestRemaining > 0, count >= requestRemaining {
          // A frame already in progress cannot be a response to this request.
          framePredatesRequest = decoder.hasPartialFrame
          let now = ContinuousClock.now
          if replies == 0 {
            earlyInput = receivedBytes || framePredatesRequest
            submittedAt = now
          }
          // Only classify input consumed after the current query finished local submission.
          lastQueryAt = now
          receivedBytes = false
          receivedAck = false
          receivedOther = false
        }
        requestRemaining = max(0, requestRemaining - count)
      }
    }
  }
#endif
