#if DEBUG
  import Foundation
  import Observation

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
    private var outbound = ClipQuery().request.encoded
    private var awaitingSend = true

    var mode: Mode? { outbound.isEmpty ? query.reading?.mode : nil }

    mutating func receive(_ bytes: ArraySlice<UInt8>) throws {
      for byte in bytes {
        guard let frame = try decoder.append(byte) else { continue }
        guard query.reading == nil else { throw ClipFailure.inconsistent }
        let current = query.request
        let response = try query.receive(frame)
        if current != query.request || query.reading != nil {
          guard !awaitingSend else { throw ClipFailure.inconsistent }
          awaitingSend = true
        }
        outbound += response.flatMap(\.encoded)
        guard outbound.count <= 4096 else { throw ClipFailure.malformed }
      }
    }

    mutating func flush(_ send: ([UInt8]) -> Int) throws {
      while !outbound.isEmpty {
        let count = send(outbound)
        guard count >= 0, count <= outbound.count else { throw ClipFailure.disconnected }
        guard count > 0 else { return }
        outbound.removeFirst(count)
      }
      awaitingSend = false
    }
  }
#endif
