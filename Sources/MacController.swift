#if os(macOS)
  import CoreBluetooth
  import Foundation
  import Observation

  @MainActor @Observable final class MacController {
    typealias Sample = MacClipReader.Snapshot
    typealias Exchange = @MainActor (Mode?, Sample?) async throws -> Sample

    private(set) var state = ClipState()
    private var sample: Sample?
    private var generation = 0
    private var monitoring = false
    private var authorizedRead = false
    private var lastSuccess: ContinuousClock.Instant?
    @ObservationIgnored private var operation: Task<Void, Never>?
    private let exchange: Exchange
    private let authorized: () -> Bool
    private let backoff: Duration
    private let outputs: () throws -> [Output]

    init(
      outputs: @escaping () throws -> [Output] = SystemAudio.read,
      authorized: @escaping () -> Bool = { CBManager.authorization == .allowedAlways },
      backoff: Duration = .milliseconds(650),
      exchange: @escaping Exchange = MacClipReader.exchange
    ) {
      self.outputs = outputs
      self.authorized = authorized
      self.backoff = backoff
      self.exchange = exchange
    }

    func present() {
      if !monitoring {
        monitoring = true
        Task { [weak self] in
          await SystemAudio.observe { self?.refresh() }
        }
      }
      refresh()
      // Opening the menu rechecks a stale sample without continuously polling the headset.
      if visible, !state.headset.pending, state.headset.confirmed != nil,
        let lastSuccess, lastSuccess.duration(to: .now) > .seconds(10)
      {
        read()
      }
    }

    private var visible: Bool { state.detection == .current || state.detection == .available }

    func refresh() {
      let before = state
      state.refresh(using: outputs)
      guard before.detection != state.detection || before.routeIDs != state.routeIDs else { return }
      generation += 1
      operation?.cancel()
      operation = nil
      sample = nil
      lastSuccess = nil
      if visible && (authorizedRead || authorized()) { read() }
    }

    func read() { start(nil) }

    func select(_ mode: Mode) {
      guard state.headset.canChange, sample != nil else { return }
      start(mode)
    }

    private func start(_ target: Mode?) {
      guard visible, !state.headset.pending else { return }
      let prior = sample
      sample = nil
      generation += 1
      let token = generation
      state.headset = target.map(HeadsetRead.switching) ?? .loading
      operation = Task {
        defer { if generation == token { operation = nil } }
        do {
          let outcome: Sample
          do {
            outcome = try await exchange(target, prior)
          } catch let error as ClipFailure where target == nil && Self.transient(error) {
            guard generation == token, !Task.isCancelled else { return }
            state.headset = .retrying
            try await Task.sleep(for: backoff)
            try Task.checkCancellation()
            outcome = try await exchange(nil, nil)
          }
          guard generation == token, !Task.isCancelled else { return }
          authorizedRead = true
          sample = outcome
          lastSuccess = .now
          state.headset =
            outcome.reading.firmware == ClipTransaction.supportedFirmware
            ? .result(outcome.reading.mode) : .readOnly(outcome.reading.mode)
        } catch {
          guard generation == token, !Task.isCancelled else { return }
          if error as? ClipFailure == .permission { authorizedRead = false }
          state.headset = .failure(Self.message(error, changing: target != nil))
        }
      }
    }

    private static func transient(_ failure: ClipFailure) -> Bool {
      [.timeout, .disconnected, .inconsistent].contains(failure)
    }

    private static func message(_ error: Error, changing: Bool) -> String {
      switch error {
      case ClipFailure.permission: "请在「系统设置 → 隐私与安全性 → 蓝牙」允许 Sonique 访问。"
      case ClipFailure.ambiguous: "发现多副 Clip，请仅连接一副后重试。"
      case ClipFailure.unsupported: "未确认这副耳机支持全部四种音效。"
      default: changing ? "未能确认切换结果，请重新读取。" : "读取失败，请检查耳机连接后重试。"
      }
    }

    func waitUntilIdle() async { await operation?.value }
  }
#endif
