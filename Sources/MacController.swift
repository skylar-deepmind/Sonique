#if os(macOS)
  import CoreBluetooth
  import Foundation
  import Observation

  @MainActor @Observable final class MacController {
    typealias Sample = MacClipReader.Snapshot
    typealias Exchange = @MainActor (Mode?, Sample?) async throws -> Sample

    typealias NoiseSample = MacClipReader.Bound<XM5Reading>
    typealias NoiseExchange = @MainActor (NoiseMode?, NoiseSample?) async throws -> NoiseSample

    private let volumeControl: VolumeControl
    private(set) var volume: OutputVolume?
    private(set) var volumeError = false
    private let noiseExchange: NoiseExchange
    private var noiseSample: NoiseSample?
    private(set) var noise: ModeRead<NoiseMode> = .idle
    var pending: Bool { state.headset.pending || noise.pending }
    var changing: Bool { state.headset.changing || noise.changing }
    private(set) var state = ClipState()
    private(set) var links: [Headphone: ClipLink] = [:]
    var link: ClipLink { links[.clip] ?? .unchecked }
    private var currentLink: ClipLink? { state.currentHeadphone.flatMap { links[$0] } }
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
      volumeControl: VolumeControl = VolumeControl(),
      noiseExchange: @escaping NoiseExchange = MacClipReader.noise,
      outputs: @escaping () throws -> [Output] = SystemAudio.read,
      routing: MacRouting = .system,
      authorized: @escaping () -> Bool = { CBManager.authorization == .allowedAlways },
      backoff: Duration = .milliseconds(650),
      exchange: @escaping Exchange = MacClipReader.exchange
    ) {
      self.volumeControl = volumeControl
      self.noiseExchange = noiseExchange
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
      if visible, !pending, state.headset.confirmed != nil || noise.confirmed != nil,
        let lastSuccess, lastSuccess.duration(to: .now) > .seconds(10)
      {
        read()
      }
    }

    private var visible: Bool {
      state.currentHeadphone != nil && state.currentOutput?.routeID != nil
        && (currentLink == .connected || currentLink == .unchecked)
    }

    func refresh() {
      let before = state
      let oldLink = currentLink
      for model in Headphone.allCases { links[model] = routing.link(model) }
      state.refresh(using: outputs)
      if before.outputs != state.outputs || oldLink != currentLink { routeError = nil }
      if before.currentOutput != state.currentOutput { volumeError = false }
      refreshVolume()
      guard
        before.currentOutput != state.currentOutput
          || before.currentHeadphone != state.currentHeadphone || oldLink != currentLink
          || (state.currentHeadphone == .clip && before.routeIDs != state.routeIDs)
      else { return }
      invalidateMode()
      if routeProgress == nil { readIfAuthorized() }
    }

    func refreshVolume() {
      guard let id = state.currentOutput?.routeID else {
        volume = nil
        return
      }
      volume = try? volumeControl.read(id)
    }

    func changeVolume(_ output: Output, _ action: VolumeAction) {
      guard routeProgress == nil, let id = output.routeID, output == state.currentOutput else {
        return
      }
      if case .level(let value) = action, !(0...1).contains(value) { return }
      guard let observed = try? outputs(), observed.filter(\.current) == [output] else {
        refresh()
        return
      }
      do {
        try volumeControl.write(id, action)
        volumeError = false
      } catch { volumeError = true }
      refreshVolume()
    }

    private func invalidateMode() {
      state.headset = .idle
      noise = .idle
      noiseSample = nil
      generation += 1
      operation?.cancel()
      operation = nil
      sample = nil
      lastSuccess = nil
    }

    private func readIfAuthorized() {
      if visible && (authorizedRead || authorized()) { read() }
    }

    func connect(_ model: Headphone = .clip) {
      guard routeProgress == nil, !changing, let expected = links[model] else { return }
      refresh()
      guard expected == links[model], state.detection != .failed,
        !state.outputs.contains(where: { $0.headphone == model }),
        expected == .paired || expected == .unchecked
      else { return }
      let requestingAccess = expected == .unchecked
      invalidateMode()
      routeError = nil
      routeProgress = requestingAccess ? "正在检查蓝牙…" : "正在连接 " + model.shortName + "…"
      routeTask = Task {
        defer { endRouting() }
        do {
          try await routing.connect(model, expected)
          refresh()
          guard !requestingAccess else { return }
          for _ in 0..<25 {
            if state.outputs.contains(where: { $0.headphone == model }) { return }
            try await Task.sleep(for: routing.interval)
            refresh()
          }
        } catch { refresh() }
        if !state.outputs.contains(where: { $0.headphone == model }) {
          routeError = "未找到 " + model.shortName + " 输出，请检查系统蓝牙设置。"
        }
      }
    }

    func choose(_ output: Output) {
      guard routeProgress == nil, !changing, !output.current,
        let id = output.routeID, state.canChoose(output)
      else { return }
      let original = state.outputs.first(where: \.current)
      refresh()
      guard !changing, state.canChoose(output),
        state.outputs.first(where: \.current) == original
      else {
        routeError = "输出已变化，请重新选择。"
        return
      }
      // A slow automatic mode read must not prevent leaving Clip.
      invalidateMode()
      routeError = nil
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
      if state.headset == .idle && noise == .idle { readIfAuthorized() }
    }

    func refreshAndRead() {
      refresh()
      read()
    }

    func read() {
      if state.currentHeadphone == .xm5 { startNoise(nil) } else { start(nil) }
    }

    func selectNoise(_ target: NoiseMode) {
      refresh()
      guard noise.canChange, noise.confirmed != target, noiseSample != nil else { return }
      startNoise(target)
    }

    private func startNoise(_ target: NoiseMode?) {
      guard visible, state.currentHeadphone == .xm5, routeProgress == nil, !pending else { return }
      let prior = noiseSample
      noiseSample = nil
      generation += 1
      let token = generation
      noise = target.map(ModeRead.switching) ?? .loading
      operation = Task {
        defer { if generation == token { operation = nil } }
        do {
          try Task.checkCancellation()
          let outcome = try await noiseExchange(target, prior)
          guard generation == token, !Task.isCancelled else { return }
          if currentLink == .unchecked { links[.xm5] = routing.link(.xm5) }
          authorizedRead = true
          noiseSample = outcome
          lastSuccess = .now
          noise =
            outcome.reading.writable
            ? .result(outcome.reading.mode) : .readOnly(outcome.reading.mode)
        } catch {
          guard generation == token, !Task.isCancelled else { return }
          if error as? ClipFailure == .permission { authorizedRead = false }
          noise = .failure(Self.message(error, changing: target != nil))
        }
      }
    }

    func select(_ mode: Mode) {
      refresh()
      guard state.headset.canChange, state.headset.confirmed != mode, sample != nil else { return }
      start(mode)
    }

    private func start(_ target: Mode?) {
      guard visible, state.currentHeadphone == .clip, routeProgress == nil, !pending else { return }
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
          if link == .unchecked { links[.clip] = routing.link(.clip) }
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
      case ClipFailure.ambiguous: "请仅连接一副同型号耳机后重试。"
      case ClipFailure.unsupported: "未确认耳机支持模式切换。"
      default: changing ? "未能确认切换结果，请重新读取。" : "读取失败，请检查耳机连接后重试。"
      }
    }

    func waitUntilIdle() async {
      await routeTask?.value
      await operation?.value
    }
  }
#endif
