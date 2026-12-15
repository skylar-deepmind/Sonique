#if os(macOS)
  import SwiftUI

  private let blue = Color(red: 0.035, green: 0.43, blue: 0.93)

  private struct MenuPress: ButtonStyle {
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
      configuration.label
        .contentShape(Rectangle())
        .opacity(configuration.isPressed ? 0.62 : hovering && enabled ? 0.82 : 1)
        .onHover { hovering = $0 }
    }
  }

  struct QuickPanel: View {
    let state: ClipState
    let links: [Headphone: ClipLink]
    let noise: ModeRead<NoiseMode>
    let volume: OutputVolume?
    let backgroundRoom: BackgroundRoom?
    let progress: RoutingActivity?
    let error: String?
    let refresh: () -> Void
    let select: (Mode) -> Void
    let selectRoom: (BackgroundRoom) -> Void
    let selectNoise: (NoiseMode) -> Void
    let changeVolume: (Output, VolumeAction) -> Void
    let connect: (Headphone) -> Void
    let choose: (Output) -> Void
    let disconnect: (Output) -> Void
    let quit: () -> Void

    @State private var drag: RoomDrag?
    @GestureState private var tracking = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @Namespace private var indicator
    private var pending: Bool { state.headset.pending || noise.pending }
    private var locked: Bool { progress != nil || state.headset.changing || noise.changing }
    private var movement: Animation? { reduceMotion ? nil : .smooth(duration: 0.36) }

    var body: some View {
      panel(drag: tracking ? drag : nil)
    }

    func panel(drag: RoomDrag?) -> some View {
      let waves = drag?.showing == true
      return VStack(spacing: 0) {
        HStack(spacing: 0) {
          device(.clip)
          device(.xm5)
          outputMenu.frame(width: 55, height: 38)
            .overlay(alignment: .leading) { Divider().frame(height: 16) }
        }
        .accessibilityElement(children: .contain).accessibilityLabel("声音输出")
        .animation(movement, value: state.currentHeadphone)
        volumeBar.frame(maxWidth: .infinity).frame(height: 26)
          .opacity(waves ? 0 : 1).allowsHitTesting(!waves).accessibilityHidden(waves)
          .overlay {
            if waves, let drag {
              GeometryReader { bounds in
                // Center the middle wave over the second of the four Clip controls.
                MacRoomWaves(position: reduceMotion ? CGFloat(drag.choice.rawValue) : drag.position)
                  .frame(width: bounds.size.width * 0.70, height: bounds.size.height)
                  .position(x: bounds.size.width * 3 / 8, y: bounds.size.height / 2)
              }.allowsHitTesting(false)
            }
          }
          .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: waves)
          .padding(.top, 7)
          .animation(movement, value: state.currentOutput?.routeID)
        if let model = state.currentHeadphone {
          modeRow(model)
            .padding(.top, 8)
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .offset(y: -9)))
        }
        if let message {
          Text(message).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true).padding(.top, 9)
        }
      }
      .buttonStyle(MenuPress())
      .padding(.horizontal, 14).padding(.top, 6).padding(.bottom, 12).frame(width: 244)
      .animation(movement, value: state.currentHeadphone)
    }

    private var message: String? {
      if let error { return error }
      if state.detection == .failed { return "无法读取音频输出，请刷新。" }
      if state.detection == .checking { return "正在检查…" }
      if state.outputs.isEmpty { return "暂无可用输出，请刷新。" }
      if state.currentOutput?.headphone != nil && state.currentHeadphone == nil {
        return "检测到多副同型号耳机，请只连接一副。"
      }
      guard let model = state.currentHeadphone, progress == nil else { return nil }
      switch links[model] {
      case .denied: return "请在「系统设置 → 隐私与安全性 → 蓝牙」允许访问。"
      case .connected, .unchecked: break
      default: return "请在系统蓝牙设置中检查 " + model.shortName + "。"
      }
      return model == .clip ? hint(state.headset) : hint(noise)
    }

    private func hint<M>(_ status: ModeRead<M>) -> String? {
      switch status {
      case .idle: "点「…」刷新读取耳机模式。"
      case .failure(let message): message
      case .readOnly: "当前固件仅支持读取。"
      default: nil
      }
    }

    private func device(_ model: Headphone) -> some View {
      let link = links[model] ?? .unchecked
      let action = state.action(for: model, link: link)
      let selected = state.currentHeadphone == model
      let busy = progress?.model == model
      let label =
        busy
        ? (progress == .disconnecting(model) ? "正在断开 " : "正在连接 ") + model.rawValue
        : action == .connect && link == .unchecked
          ? "检查蓝牙 · " + model.rawValue : action.title(model)
      return Button {
        switch action {
        case .connect: connect(model)
        case .choose(let output): choose(output)
        case .disconnect(let output): disconnect(output)
        case .unavailable: break
        }
      } label: {
        let glyph: MacGlyph = model == .clip ? .clip : .xm5
        glyph.icon(model == .clip ? 29 : 27)
          .brightness(scheme == .dark ? 0.15 : 0)
          .shadow(color: scheme == .dark ? .white.opacity(0.52) : .clear, radius: 0.75)
          .opacity(action.enabled || busy ? 1 : 0.42)
          .phaseAnimator(busy && !reduceMotion ? [false, true] : [false]) { icon, pulse in
            icon.scaleEffect(pulse ? 0.94 : 1).opacity(pulse ? 0.48 : 1)
          } animation: { _ in
            .easeInOut(duration: 0.45)
          }
          .padding(.bottom, 3).frame(width: 55, height: 38)
          .overlay(alignment: .bottom) {
            if selected {
              Capsule().fill(blue).frame(width: 12, height: 2)
                .matchedGeometryEffect(id: "current", in: indicator)
            }
          }
      }
      .disabled(locked || !action.enabled)
      .accessibilityLabel(label).help(label)
      .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var outputMenu: some View {
      let current = state.currentOutput
      let ordinary = current?.headphone == nil ? current : nil
      let label = ordinary.map { $0.name + " · 切换输出" } ?? "其他音频输出"
      return Menu {
        ForEach(state.otherOutputs, id: \.routeID) { output in
          Button {
            choose(output)
          } label: {
            Label(
              output.name.isEmpty ? "未知输出" : output.name,
              systemImage: output.current ? "checkmark" : output.symbol)
          }.disabled(locked || !state.canChoose(output))
        }
        Divider()
        Button("刷新输出和模式", action: refresh).disabled(pending || locked)
        Divider()
        Button("退出 Sonique", action: quit).disabled(locked)
      } label: {
        HStack(spacing: 5) {
          Image(systemName: ordinary?.symbol ?? "ellipsis")
            .font(.system(size: 16, weight: .medium))
          if ordinary != nil {
            Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
          }
        }.frame(width: 44, height: 35).contentShape(Rectangle())
      }
      .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
      .accessibilityLabel(label).help(label)
    }

    @ViewBuilder private var volumeBar: some View {
      if let output = state.currentOutput, let volume {
        let muted = volume.muted == true
        HStack(spacing: 9) {
          Button {
            changeVolume(output, .mute(!muted))
          } label: {
            Image(
              systemName: muted || volume.level == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill"
            )
            .frame(width: 23, height: 26).foregroundStyle(.secondary)
          }.disabled(volume.muted == nil)
            .help(muted ? "取消静音" : "静音").accessibilityLabel(muted ? "取消静音" : "静音")
          Slider(
            value: Binding(get: { volume.level }, set: { changeVolume(output, .level($0)) }),
            in: 0...1
          )
          .tint(blue).accessibilityLabel("输出音量")
          .help(
            output.name + " · " + volume.level.formatted(.percent.precision(.fractionLength(0))))
        }.disabled(progress != nil).id(output.routeID)
      } else if let output = state.currentOutput {
        Label("请在设备上调节音量", systemImage: "speaker.badge.exclamationmark")
          .font(.callout).foregroundStyle(.secondary).help(output.name)
      } else {
        Color.clear
      }
    }

    private func modeRow(_ model: Headphone) -> some View {
      let tiles =
        model == .clip
        ? tiles(state.headset, Mode.allCases, glyph: { $0.glyph }, select: select)
        : tiles(noise, NoiseMode.allCases, glyph: { $0.glyph }, select: selectNoise)
      return HStack(spacing: 0) {
        ForEach(tiles.indices, id: \.self) { index in
          let tile = tiles[index]
          Group {
            if tile.glyph == .background, let room = backgroundRoom, !locked {
              roomControl(tile, room: room)
            } else {
              Button(action: tile.select) { disk(tile) }
                .disabled(locked || !tile.enabled || tile.selected)
                .help(tile.label)
            }
          }
          .accessibilityLabel(tile.label)
          .accessibilityAddTraits(tile.selected ? .isSelected : [])
        }
      }
      .accessibilityElement(children: .contain).accessibilityLabel("耳机模式")
    }

    private func disk(_ tile: Tile) -> some View {
      tile.glyph.icon(19)
        .id(tile.glyph).transition(.opacity)
        .foregroundStyle(tile.selected ? .white : Color.primary.opacity(tile.enabled ? 0.77 : 0.45))
        .frame(width: 37, height: 37)
        .background(tile.selected ? blue : Color.primary.opacity(0.075), in: Circle())
        .overlay {
          if tile.sending { Circle().stroke(blue.opacity(0.6), lineWidth: 1.5) }
        }
        .frame(maxWidth: .infinity)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: tile.selected)
    }

    private func roomControl(_ tile: Tile, room: BackgroundRoom) -> some View {
      disk(tile)
        .contentShape(Rectangle())
        .gesture(
          DragGesture(minimumDistance: 0)
            .updating($tracking) { _, active, _ in active = true }
            .onChanged { value in
              if drag == nil { drag = RoomDrag(room) }
              drag?.move(value.translation)
            }
            .onEnded { value in
              defer { drag = nil }
              guard var gesture = drag, gesture.origin == room else { return }
              gesture.move(value.translation)
              guard !gesture.cancelled else { return }
              if gesture.showing {
                selectRoom(gesture.choice)
              } else if abs(value.translation.height) < 5 {
                tile.select()
              }
            }
        )
        .task(id: tracking) {
          guard tracking else {
            drag = nil
            return
          }
          do { try await Task.sleep(for: .milliseconds(220)) } catch { return }
          if drag?.cancelled == false { drag?.showing = true }
        }
        .onDisappear { drag = nil }
        .focusable()
        .onKeyPress(keys: [.leftArrow, .rightArrow, .space, .return]) { key in
          guard !tracking else { return .ignored }
          switch key.key {
          case .leftArrow: selectRoom(room.stepped(by: -1))
          case .rightArrow: selectRoom(room.stepped(by: 1))
          default: tile.select()
          }
          return .handled
        }
        .help("背景音 · " + room.name + " · 左右拖动调节距离")
        .accessibilityRepresentation {
          Button(tile.label, action: tile.select)
            .accessibilityValue(room.name)
            .accessibilityAction(named: "近一档") { selectRoom(room.stepped(by: -1)) }
            .accessibilityAction(named: "远一档") { selectRoom(room.stepped(by: 1)) }
        }
    }

    private struct Tile {
      let glyph: MacGlyph
      let label: String
      let enabled: Bool
      let selected: Bool
      let sending: Bool
      let select: () -> Void
    }

    private func tiles<M>(
      _ status: ModeRead<M>, _ choices: [M], glyph: (M) -> MacGlyph,
      select: @escaping (M) -> Void
    ) -> [Tile] {
      choices.map { choice in
        let icon = glyph(choice)
        let label = icon == .off ? "降噪与环境声均关闭" : choice.rawValue
        return Tile(
          glyph: icon,
          label: status.pending ? label + " · " + status.title : label,
          enabled: status.canChange, selected: status.confirmed == choice,
          sending: status == .switching(choice), select: { select(choice) })
      }
    }
  }
#endif
