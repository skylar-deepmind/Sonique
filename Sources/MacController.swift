#if os(macOS)
  import CoreBluetooth
  import Foundation
  import Observation

  @MainActor @Observable final class MacController {
    typealias Sample = MacClipReader.Snapshot
    typealias Exchange = @MainActor (Mode?, Sample?) async throws -> Sample

    let music: BackgroundMusic
    private(set) var state = ClipState()
    private(set) var link: ClipLink = .unchecked
    private(set) var routeProgress: String?
    private(set) var routeError: String?
    private let routing: MacRouting
    @ObservationIgnored private var routeTask: Task<Void, Never>?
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
      music: BackgroundMusic = BackgroundMusic(),
      outputs: @escaping () throws -> [Output] = SystemAudio.read,
      routing: MacRouting = .system,
      authorized: @escaping () -> Bool = { CBManager.authorization == .allowedAlways },
      backoff: Duration = .milliseconds(650),
      exchange: @escaping Exchange = MacClipReader.exchange
    ) {
      self.music = music
      self.outputs = outputs
      self.routing = routing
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

    private var visible: Bool {
      state.detection == .current && state.routeIDs.count == 1
        && (link == .connected || link == .unchecked)
    }

    func refresh() {
      let before = state
      let oldLink = link
      link = routing.link()
      state.refresh(using: outputs)
      music.update(output: state.xm5Output)
      if before.outputs != state.outputs || oldLink != link { routeError = nil }
      guard
        before.detection != state.detection || before.routeIDs != state.routeIDs
          || oldLink != link
      else { return }
      invalidateMode()
      if routeProgress == nil { readIfAuthorized() }
    }

    private func invalidateMode() {
      state.headset = .idle
      generation += 1
      operation?.cancel()
      operation = nil
      sample = nil
      lastSuccess = nil
    }

    private func readIfAuthorized() {
      if visible && (authorizedRead || authorized()) { read() }
    }

    func connect() {
      guard routeProgress == nil, !state.headset.pending else { return }
      let expected = link
      refresh()
      guard expected == link, state.detection == .missing,
        link == .paired || link == .unchecked
      else { return }
      let requestingAccess = link == .unchecked
      routeError = nil
      routeProgress = requestingAccess ? "正在检查蓝牙…" : "正在连接 Clip…"
      routeTask = Task {
        defer { endRouting() }
        do {
          try await routing.connect(expected)
          refresh()
          guard !requestingAccess else { return }
          // A Bluetooth link alone does not imply that macOS has created an audio output.
          for _ in 0..<25 where state.detection == .missing && link == .connected {
            try await Task.sleep(for: routing.interval)
            refresh()
          }
        } catch {
          refresh()
          if state.detection == .missing {
            routeError = "未能连接，请在「系统设置 → 蓝牙」中检查 Clip。"
          }
        }
      }
    }

    func choose(_ output: Output) {
      guard routeProgress == nil, !state.headset.changing, !output.current,
        let id = output.routeID, state.canChoose(output)
      else { return }
      let original = state.outputs.first(where: \.current)
      refresh()
      guard !state.headset.changing, state.canChoose(output),
        state.outputs.first(where: \.current) == original
      else {
        routeError = "输出已变化，请重新选择。"
        return
      }
      // A slow automatic mode read must not prevent leaving Clip.
      invalidateMode()
      routeError = nil
      music.stop()
      routeProgress = "正在切换输出…"
      do {
        try routing.select(id)
      } catch {
        refresh()
        routeError = "无法切换，请在「系统设置 → 声音」中选择输出。"
        endRouting()
        return
      }
      routeTask = Task {
        defer { endRouting() }
        for attempt in 0...10 {
          if attempt > 0 { try? await Task.sleep(for: routing.interval) }
          refresh()
          let current = state.outputs.first(where: \.current)
          if current?.routeID == id, current?.name == output.name,
            current?.bluetooth == output.bluetooth
          {
            return
          }
          if current != original || !state.outputs.contains(output) { break }
        }
        routeError = "未确认输出切换，请检查当前输出。"
      }
    }

    private func endRouting() {
      routeProgress = nil
      routeTask = nil
      if state.headset == .idle { readIfAuthorized() }
    }

    func setBackgroundMusic(_ enabled: Bool) {
      guard enabled else {
        music.stop()
        return
      }
      let expected = state.xm5Output
      refresh()
      guard let expected, expected == state.xm5Output, routeProgress == nil else { return }
      music.enable()
    }

    func refreshAndRead() {
      refresh()
      read()
    }

    func read() { start(nil) }

    func select(_ mode: Mode) {
      refresh()
      guard state.headset.canChange, state.headset.confirmed != mode, sample != nil else { return }
      start(mode)
    }

    private func start(_ target: Mode?) {
      guard visible, routeProgress == nil, !state.headset.pending else { return }
      let prior = sample
      sample = nil
      generation += 1
      let token = generation
      state.headset = target.map(HeadsetRead.switching) ?? .loading
      operation = Task {
        defer { if generation == token { operation = nil } }
        do {
          try Task.checkCancellation()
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
          if link == .unchecked { link = routing.link() }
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

    func waitUntilIdle() async {
      await routeTask?.value
      await operation?.value
    }
  }
#endif
