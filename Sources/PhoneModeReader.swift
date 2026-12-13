#if DEBUG
  import Foundation
  import Observation

  enum PhoneReadFailure: Error, Equatable {
    case identity, session, lostAccessory, stream, notSent, finalAck
    case opening, openingInput, openingOutput, pendingInput
    case silence, silentAfterRetry, acknowledged, incomplete, otherFrames
    case noReply(Int)
    case invalidReply(Int)
    case changed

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
      case .silentAfterRetry: "已重试一次，仍未收到任何数据。"
      case .acknowledged: "只收到通信确认，未收到版本回复。"
      case .incomplete: "收到数据，但未能读出完整回复。"
      case .otherFrames: "收到其他消息，未收到版本回复。"
      case .noReply(let count): "读取超时，已核对 \(count)/7 项。"
      case .invalidReply(let count): "耳机回复未通过校验，已核对 \(count)/7 项。"
      case .changed: "读取时音效状态不一致，请重试。"
      }
    }
  }

  @MainActor @Observable final class PhoneModeReader {
    private(set) var status: HeadsetRead = .idle
    private let route: @MainActor () -> String?
    private let query: @MainActor (String) async throws -> Mode
    private var binding: String?
    @ObservationIgnored private var request: Task<Void, Never>?
    private var launchReadPending: Bool

    init(
      readOnLaunch: Bool = false,
      route: @escaping @MainActor () -> String?,
      query: @escaping @MainActor (String) async throws -> Mode
    ) {
      self.route = route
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
      request?.cancel()
      request = nil
      binding = current
      status = .idle
    }

    private func reportLaunch(_ text: String) {
      try? FileHandle.standardOutput.write(contentsOf: Data("Sonique mode: \(text)\n".utf8))
    }

    func read(report: Bool = false) {
      guard let binding, binding == route() else {
        if report { reportLaunch("no current route") }
        refresh(active: false)
        return
      }
      guard request == nil else { return }
      status = .loading
      request = Task { [weak self, query] in
        guard !Task.isCancelled else { return }
        let started = ContinuousClock.now
        let result: HeadsetRead
        do {
          result = .readOnly(try await query(binding))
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
        self.status = self.route() == binding ? result : .idle
        if report {
          let elapsed = started.duration(to: .now).components
          let milliseconds = elapsed.seconds * 1000 + elapsed.attoseconds / 1_000_000_000_000_000
          let prefix = "\(milliseconds) ms · "
          switch self.status {
          case .readOnly(let mode): self.reportLaunch(prefix + mode.rawValue)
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
    private var decoder = MDRFrame.Decoder()
    private var query = ClipQuery()
    private var outbound: [UInt8]
    private var requestRemaining: Int
    private(set) var replies = 0
    private var receivedBytes = false
    private var receivedAck = false
    private var receivedOther = false
    private var retryAt: ContinuousClock.Instant?
    private var retried = false

    init() {
      outbound = query.request.encoded
      requestRemaining = outbound.count
    }

    var mode: Mode? { outbound.isEmpty ? query.reading?.mode : nil }

    var timeout: PhoneReadFailure {
      if query.reading != nil { return .finalAck }
      if requestRemaining > 0 && replies == 0 { return retried ? .stream : .notSent }
      if replies > 0 { return .noReply(replies) }
      if receivedOther { return .otherFrames }
      if receivedAck { return .acknowledged }
      if receivedBytes { return .incomplete }
      return retried ? .silentAfterRetry : .silence
    }

    mutating func receive(_ bytes: ArraySlice<UInt8>) throws {
      if !bytes.isEmpty { receivedBytes = true }
      for byte in bytes {
        guard let frame = try decoder.append(byte) else { continue }
        guard query.reading == nil else { throw ClipFailure.inconsistent }
        if frame.table == 1 && frame.payload.isEmpty {
          receivedAck = true
        } else {
          receivedOther = true
        }
        var candidate = query
        let response = try candidate.receive(frame)
        outbound += response.flatMap(\.encoded)
        guard outbound.count <= 4096 else { throw ClipFailure.malformed }
        if candidate.request != query.request || candidate.reading != nil {
          guard requestRemaining == 0 else { throw ClipFailure.inconsistent }
          query = candidate
          replies += 1
          requestRemaining = query.reading == nil ? outbound.count : 0
        }
      }
    }

    mutating func retrySilentQuery(
      at now: ContinuousClock.Instant, send: ([UInt8]) -> Int
    ) throws {
      guard let retryAt, now >= retryAt, !retried, !receivedBytes, replies == 0,
        outbound.isEmpty, requestRemaining == 0
      else { return }
      let initial = ClipQuery().request.encoded
      let accepted = send(initial)
      guard accepted >= 0 && accepted <= initial.count else { throw ClipFailure.disconnected }
      guard accepted > 0 else { return }
      retried = true
      outbound = Array(initial.dropFirst(accepted))
      requestRemaining = outbound.count
    }

    mutating func flush(_ send: ([UInt8]) -> Int) throws {
      while !outbound.isEmpty {
        let count = send(outbound)
        guard count >= 0, count <= outbound.count else { throw ClipFailure.disconnected }
        guard count > 0 else { return }
        outbound.removeFirst(count)
        requestRemaining = max(0, requestRemaining - count)
      }
      if retryAt == nil && !receivedBytes {
        retryAt = ContinuousClock.now.advanced(by: .seconds(2))
      }
    }
  }
#endif
