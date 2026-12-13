#if DEBUG
  import Foundation
  import Observation

  enum PhoneReadFailure: Error, Equatable {
    case identity, session, lostAccessory, stream, notSent, finalAck
    case noReply(Int)
    case invalidReply(Int)
    case changed

    var message: String {
      switch self {
      case .identity: "无法核对耳机型号，已停止读取。"
      case .session: "已找到耳机，但无法打开音效服务。"
      case .lostAccessory: "读取时音效服务已断开，请重试。"
      case .stream: "音效通信中断，请重试。"
      case .notSent: "已打开音效服务，但查询未能发出。"
      case .finalAck: "未能完成最后确认，请重试。"
      case .noReply(0): "已提交查询，未收到有效回复。"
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

    init(
      route: @escaping @MainActor () -> String?,
      query: @escaping @MainActor (String) async throws -> Mode
    ) {
      self.route = route
      self.query = query
    }

    func refresh(active: Bool) {
      let current = active ? route() : nil
      guard binding != current else { return }
      request?.cancel()
      request = nil
      binding = current
      status = .idle
    }

    func read() {
      guard let binding, binding == route() else {
        refresh(active: false)
        return
      }
      guard request == nil else { return }
      status = .loading
      request = Task { [weak self, query] in
        guard !Task.isCancelled else { return }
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

    init() {
      outbound = query.request.encoded
      requestRemaining = outbound.count
    }

    var mode: Mode? { outbound.isEmpty ? query.reading?.mode : nil }

    var timeout: PhoneReadFailure {
      if query.reading != nil { return .finalAck }
      if requestRemaining > 0 && replies == 0 { return .notSent }
      return .noReply(replies)
    }

    mutating func receive(_ bytes: ArraySlice<UInt8>) throws {
      for byte in bytes {
        guard let frame = try decoder.append(byte) else { continue }
        guard query.reading == nil else { throw ClipFailure.inconsistent }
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

    mutating func flush(_ send: ([UInt8]) -> Int) throws {
      while !outbound.isEmpty {
        let count = send(outbound)
        guard count >= 0, count <= outbound.count else { throw ClipFailure.disconnected }
        guard count > 0 else { return }
        outbound.removeFirst(count)
        requestRemaining = max(0, requestRemaining - count)
      }
    }
  }
#endif
