#if os(macOS)
  import CoreBluetooth
  import Foundation
  import Observation

  @MainActor @Observable final class MacController {
    typealias Sample = MacClipReader.Snapshot
    typealias Exchange = @MainActor (Mode?, Sample?, BackgroundRoom?) async throws -> Sample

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
    private(set) var routeProgress: RoutingActivity?
    private var previousOutput: Output?
    private(set) var routeError: String?
    private let routing: MacRouting
    @ObservationIgnored private var routeTask: Task<Void, Never>?
    private var sample: Sample?
    private var generation = 0
    @ObservationIgnored private var connectionObserver: MacConnectionObserver?
    @ObservationIgnored private var linkCheck: Task<Void, Never>?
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
      if monitoring, connectionObserver == nil {
        connectionObserver = MacConnectionObserver { [weak self] in self?.refresh() }
      }
      let before = state
      let oldLink = currentLink
      for model in Headphone.allCases { links[model] = routing.link(model) }
      state.refresh(using: outputs)
      if let current = state.currentOutput, current.headphone == nil, current.selectable,
        current.routeID != nil
      {
        previousOutput = current
      } else if let previousOutput, !state.outputs.contains(previousOutput.inactive) {
        self.previousOutput = nil
      }
      if before.outputs != state.outputs || oldLink != currentLink { routeError = nil }
      if before.currentOutput != state.currentOutput { volumeError = false }
      refreshVolume()
      guard
        before.currentOutput != state.currentOutput
          || before.currentHeadphone != state.currentHeadphone || oldLink != currentLink
          || (state.currentHeadphone == .clip && before.routeIDs != state.routeIDs)
      else { return }
      invalidateMode()
      linkCheck?.cancel()
      // Core Audio can publish the current route before Bluetooth reports its link.
      // Recheck briefly without repeating a connection, selection or mode write.
      if currentLink == .paired, let output = state.currentOutput, output.routeID != nil {
        linkCheck = Task { [weak self, interval = routing.interval] in
          for _ in 0..<10 {
            do { try await Task.sleep(for: interval) } catch { return }
            guard let self, !Task.isCancelled, self.state.currentOutput == output,
              self.currentLink == .paired
            else { return }
            self.refresh()
          }
        }
      }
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
      let original = state.currentOutput
      routeError = nil
      routeProgress = .connecting(model)
      routeTask = Task {
        defer { endRouting() }
        do {
          try await routing.connect(model, expected)
          refresh()
          guard expected == .paired else { return }
          // Complete only this tap, while its original route is still current.
          for attempt in 0...25 {
            let arrived = state.currentHeadphone == model
            if arrived && links[model] == .connected { return }
            guard arrived || state.currentOutput == original, state.detection != .failed else {
              break
            }
            if let target = state.outputs.first(where: { $0.headphone == model }),
              links[model] == .connected, state.canChoose(target)
            {
              if requestSelection(target) { await verifySelection(target, original: original) }
              return
            }
            if attempt < 25 {
              try await Task.sleep(for: routing.interval)
              refresh()
            }
          }
        } catch { refresh() }
        if state.currentHeadphone != model {
          routeError = "未确认 " + model.shortName + " 输出，请重试。"
        }
      }
    }

    func disconnect(_ output: Output) {
      guard routeProgress == nil, !changing, let model = output.headphone,
        state.currentHeadphone == model, output == state.currentOutput,
        output.routeID != nil, links[model] == .connected
      else { return }
      let fallback = previousOutput?.inactive
      let reading = operation
      if pending { invalidateMode() }
      routeError = nil
      routeProgress = .disconnecting(model)
      routeTask = Task {
        defer { endRouting() }
        // Let any cancelled RFCOMM read close its channel first.
        await reading?.value
        refresh()
        guard state.currentOutput == output, state.currentHeadphone == model,
          links[model] == .connected
        else {
          routeError = "输出已变化，请重新选择。"
          return
        }
        do {
          try await routing.disconnect(output)
          for attempt in 0...25 {
            if attempt > 0 { try await Task.sleep(for: routing.interval) }
            refresh()
            guard state.detection != .failed, links[model] == .paired,
              !state.outputs.contains(where: { $0.headphone == model })
            else { continue }
            // Restore a known ordinary output only on an explicit disconnect.
            let current = state.currentOutput
            if let fallback, current?.headphone == nil, state.canChoose(fallback),
              requestSelection(fallback)
            {
              await verifySelection(fallback, original: current)
            }
            return
          }
        } catch { refresh() }
        routeError = "未确认 " + model.shortName + " 已断开，请检查蓝牙设置。"
      }
    }

    func choose(_ output: Output) {
      guard routeProgress == nil, !changing, state.canChoose(output) else { return }
      let original = state.currentOutput
      refresh()
      guard state.currentOutput == original, state.canChoose(output) else {
        routeError = "输出已变化，请重新选择。"
        return
      }
      guard requestSelection(output) else {
        endRouting()
        return
      }
      routeTask = Task {
        defer { endRouting() }
        await verifySelection(output, original: original)
      }
    }

    private func requestSelection(_ output: Output) -> Bool {
      guard let id = output.routeID, state.canChoose(output) else { return false }
      invalidateMode()
      routeError = nil
      routeProgress = .selecting(output.headphone)
      do {
        try routing.select(id)
        return true
      } catch {
        refresh()
        routeError = "无法切换，请在「系统设置 → 声音」中选择输出。"
        return false
      }
    }

    private func verifySelection(_ output: Output, original: Output?) async {
      for attempt in 0...10 {
        if attempt > 0 { try? await Task.sleep(for: routing.interval) }
        refresh()
        if state.currentOutput?.inactive == output { return }
        if state.currentOutput != original || !state.outputs.contains(output) { break }
      }
      routeError = "未确认输出切换，请检查当前输出。"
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

    var backgroundRoom: BackgroundRoom? {
      guard visible, state.currentHeadphone == .clip, state.headset.canChange, let sample else {
        return nil
      }
      return BackgroundRoom(rawValue: sample.reading.distance)
    }

    func selectRoom(_ room: BackgroundRoom) {
      refresh()
      guard let current = backgroundRoom, state.headset.confirmed != .background || current != room
      else { return }
      start(.background, room: room)
    }

    private func start(_ target: Mode?, room: BackgroundRoom? = nil) {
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
            outcome = try await exchange(target, prior, room)
          } catch let error as ClipFailure where target == nil && Self.transient(error) {
            guard generation == token, !Task.isCancelled else { return }
            state.headset = .retrying
            try await Task.sleep(for: backoff)
            try Task.checkCancellation()
            outcome = try await exchange(nil, nil, nil)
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
      await linkCheck?.value
      await operation?.value
    }
  }
#endif
