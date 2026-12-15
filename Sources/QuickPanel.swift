#if os(macOS)
  import SwiftUI

  private struct MenuPress: ButtonStyle {
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
      configuration.label
        .contentShape(Circle())
        .background(
          Color.primary.opacity(configuration.isPressed ? 0.14 : hovering && enabled ? 0.08 : 0),
          in: Circle()
        )
        .onHover { hovering = $0 }
    }
  }

  struct QuickPanel: View {
    let state: ClipState
    let links: [Headphone: ClipLink]
    let noise: ModeRead<NoiseMode>
    let volume: OutputVolume?
    let progress: String?
    let error: String?
    let refresh: () -> Void
    let select: (Mode) -> Void
    let selectNoise: (NoiseMode) -> Void
    let changeVolume: (Output, VolumeAction) -> Void
    let connect: (Headphone) -> Void
    let choose: (Output) -> Void
    let quit: () -> Void

    private var pending: Bool { state.headset.pending || noise.pending }
    private var locked: Bool { progress != nil || state.headset.changing || noise.changing }

    private var devices: [OutputButton] { OutputButton.items(state, links: links) }

    var body: some View {
      VStack(spacing: 12) {
        HStack(spacing: 6) {
          volumeBar
          icon("arrow.clockwise", "刷新输出和模式", refresh).disabled(pending || locked)
          icon("power", "退出 Sonique", quit).disabled(pending || locked)
        }
        if !devices.isEmpty {
          if devices.count > 10 {
            ScrollView { outputs }.frame(height: 96)
          } else {
            outputs
          }
        }
        if let message = progress ?? error {
          notice(message)
        } else if state.detection == .failed {
          notice("无法读取音频输出，请刷新。")
        } else if devices.isEmpty {
          notice(state.detection == .checking ? "正在检查…" : "暂无可用输出，请刷新。")
        } else if state.currentOutput?.headphone != nil && state.currentHeadphone == nil {
          notice("检测到多副同型号耳机，请只连接一副。")
        }
        if let model = state.currentHeadphone, progress == nil {
          if links[model] == .connected || links[model] == .unchecked {
            if model == .clip {
              modes(state.headset, choices: Mode.allCases, symbol: { $0.symbol }, select: select)
            } else {
              modes(noise, choices: NoiseMode.allCases, symbol: { $0.symbol }, select: selectNoise)
            }
          } else if links[model] == .denied {
            notice("请在「系统设置 → 隐私与安全性 → 蓝牙」允许访问。")
          } else {
            notice("请在系统蓝牙设置中检查 " + model.shortName + "。")
          }
        }
      }
      .buttonStyle(MenuPress()).padding(14).frame(width: 296)
    }

    @ViewBuilder private var volumeBar: some View {
      if let output = state.currentOutput, let volume {
        let muted = volume.muted == true
        HStack(spacing: 6) {
          icon(muted ? "speaker.slash.fill" : "speaker.wave.2.fill", muted ? "取消静音" : "静音") {
            changeVolume(output, .mute(!muted))
          }.disabled(volume.muted == nil)
          Slider(
            value: Binding(get: { volume.level }, set: { changeVolume(output, .level($0)) }),
            in: 0...1
          )
          .tint(.accentColor).accessibilityLabel("输出音量")
          .help(
            output.name + " · " + volume.level.formatted(.percent.precision(.fractionLength(0))))
        }.disabled(progress != nil).id(output.routeID)
      } else if let output = state.currentOutput {
        Label("请在设备上调节音量", systemImage: "speaker.badge.exclamationmark")
          .font(.callout).foregroundStyle(.secondary).frame(
            maxWidth: .infinity, alignment: .leading
          )
          .help(output.name)
      } else {
        Spacer()
      }
    }

    private func icon(_ name: String, _ label: String, _ action: @escaping () -> Void) -> some View
    {
      Button(action: action) {
        Image(systemName: name).foregroundStyle(.secondary).frame(width: 28, height: 28)
      }.help(label).accessibilityLabel(label)
    }

    private var outputs: some View {
      let columns = min(5, devices.count)
      return LazyVGrid(
        columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: columns), spacing: 8
      ) {
        ForEach(devices) { item in
          switch item {
          case .route(let output):
            let selected = output.current
            let available = state.canChoose(output)
            let name = output.name.isEmpty ? "未知输出" : output.name
            let label = selected ? "当前输出 · " + name : available ? "切换至 " + name : name + " · 不可用"
            circle(item.symbol, label, selected: selected, enabled: available) { choose(output) }
          case .headset(let model, let link):
            let action =
              switch link {
              case .paired: "连接 "
              case .unchecked: "检查蓝牙 · "
              case .connected: "蓝牙已连接，等待音频输出 · "
              default: link.title + " · "
              }
            circle(
              item.symbol, action + model.rawValue, selected: false,
              enabled: link == .paired || link == .unchecked, connectable: true
            ) { connect(model) }
          }
        }
      }.disabled(locked).accessibilityElement(children: .contain).accessibilityLabel("声音输出")
    }

    private func circle(
      _ symbol: String, _ label: String, selected: Bool, enabled: Bool,
      connectable: Bool = false, compact: Bool = false, perform: @escaping () -> Void
    ) -> some View {
      let size: CGFloat = compact ? 32 : 40
      return Button(action: perform) {
        Image(systemName: symbol)
          .font(.system(size: compact ? 15 : 18, weight: .medium))
          .foregroundStyle(selected ? Color.white : Color.primary.opacity(enabled ? 0.82 : 0.32))
          .frame(width: size, height: size)
          .background(
            selected ? Color.accentColor : Color.primary.opacity(compact ? 0.065 : 0.08),
            in: Circle()
          )
          .overlay {
            if selected {
              Circle().strokeBorder(Color.accentColor.opacity(0.55), lineWidth: 1.5).padding(-3)
            }
          }
          .overlay(alignment: .bottomTrailing) {
            if connectable {
              Image(systemName: enabled ? "plus.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 15, weight: .medium))
                .symbolRenderingMode(.palette).foregroundStyle(.white, .secondary)
                .background(.background, in: Circle())
            }
          }
      }.disabled(!enabled).help(label).accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .frame(height: size + 4)
    }

    private func modes<M: Hashable>(
      _ status: ModeRead<M>, choices: [M], symbol: @escaping (M) -> String,
      select: @escaping (M) -> Void
    ) -> some View {
      VStack(spacing: 6) {
        switch status {
        case .idle: notice("点刷新读取耳机模式。")
        case .failure(let message): notice(message)
        case .readOnly: notice("当前固件仅支持读取。")
        case .result: EmptyView()
        default: notice(status.title)
        }
        Divider().padding(.bottom, 4)
        HStack(spacing: 0) {
          ForEach(choices, id: \.self) { mode in
            let selected = status.confirmed == mode
            circle(
              symbol(mode), mode.rawValue, selected: selected,
              enabled: status.canChange && !selected, compact: true
            ) { select(mode) }
            .frame(maxWidth: .infinity)
          }
        }.padding(.horizontal, 4)
          .accessibilityElement(children: .contain).accessibilityLabel("耳机模式")
      }
    }

    private func notice(_ text: String) -> some View {
      Text(text).font(.callout).foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  extension NoiseMode {
    var symbol: String {
      switch self {
      case .cancelling: "waveform.slash"
      case .ambient: "ear"
      case .off: "minus.circle"
      }
    }
  }

  extension Mode {
    var symbol: String {
      switch self {
      case .standard: "waveform"
      case .background: "music.note"
      case .voice: "person.wave.2"
      case .leakage: "speaker.minus"
      }
    }
  }
#endif
