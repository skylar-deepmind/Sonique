#if os(macOS)
  import SwiftUI

  private struct MenuPress: ButtonStyle {
    @State private var hovering = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
      configuration.label
        .contentShape(Rectangle())
        .background(
          Color.primary.opacity(configuration.isPressed ? 0.14 : hovering && enabled ? 0.08 : 0),
          in: RoundedRectangle(cornerRadius: 8)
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
    let read: () -> Void
    let select: (Mode) -> Void
    let selectNoise: (NoiseMode) -> Void
    let changeVolume: (Output, VolumeAction) -> Void
    let connect: (Headphone) -> Void
    let choose: (Output) -> Void
    let quit: () -> Void
    @State var expanded = false

    private var pending: Bool { state.headset.pending || noise.pending }
    private var locked: Bool { progress != nil || state.headset.changing || noise.changing }

    private var shortcuts: [Headphone] {
      guard state.detection != .checking, state.detection != .failed else { return [] }
      return Headphone.allCases.filter { model in
        model != state.currentOutput?.headphone
          && !(expanded && state.outputs.contains { $0.headphone == model && state.canChoose($0) })
      }
    }

    var body: some View {
      VStack(alignment: .leading, spacing: 5) {
        HStack(spacing: 2) {
          Button {
            expanded.toggle()
          } label: {
            HStack(spacing: 8) {
              Image(systemName: symbol(state.currentOutput))
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white).frame(width: 30, height: 30)
                .background(
                  state.currentOutput == nil ? Color.secondary : Color.accentColor, in: Circle())
              Text(state.currentName ?? (state.detection == .checking ? "正在检查…" : "无音频输出"))
                .font(.headline).lineLimit(1).truncationMode(.middle)
              Image(systemName: expanded ? "chevron.up" : "chevron.down")
                .font(.caption.bold()).foregroundStyle(.secondary)
              Spacer(minLength: 0)
            }.padding(6)
          }.help("更改 Mac 默认音频输出").disabled(locked || state.outputs.isEmpty)
          icon("arrow.clockwise", "刷新输出和模式", refresh).disabled(pending || locked)
          icon("power", "退出 Sonique", quit).disabled(pending || locked)
        }
        if expanded {
          if state.outputs.count > 4 { ScrollView { choices }.frame(height: 132) } else { choices }
        }
        if let output = state.currentOutput {
          if let volume {
            HStack(spacing: 6) {
              let muted = volume.muted == true
              icon(
                muted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                muted ? "取消静音" : "静音"
              ) { changeVolume(output, .mute(!muted)) }
              .disabled(volume.muted == nil)
              Slider(
                value: Binding(get: { volume.level }, set: { changeVolume(output, .level($0)) }),
                in: 0...1
              )
              .controlSize(.small).tint(.accentColor).accessibilityLabel("输出音量")
              Text(volume.level, format: .percent.precision(.fractionLength(0)))
                .font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                .frame(width: 40, alignment: .trailing)
            }.padding(.trailing, 8).disabled(progress != nil).id(output.routeID)
          } else {
            notice("请在输出设备上调节音量。")
          }
        }
        if let message = progress ?? error {
          notice(message)
        } else if state.detection == .failed {
          notice("无法读取音频输出，请刷新。")
        } else if links.values.contains(.denied) {
          notice("请在「系统设置 → 隐私与安全性 → 蓝牙」允许访问。")
        } else if state.currentOutput?.headphone != nil && state.currentHeadphone == nil {
          notice("检测到多副同型号耳机，请只连接一副。")
        }
        if let model = state.currentHeadphone, progress == nil {
          if links[model] == .connected || links[model] == .unchecked {
            if model == .clip {
              modeList(state.headset, choices: Mode.allCases, symbol: { $0.symbol }, select: select)
            } else {
              modeList(
                noise, choices: NoiseMode.allCases, symbol: { $0.symbol }, select: selectNoise)
            }
          } else if links[model] != .denied {
            notice("请在系统蓝牙设置中检查 " + model.shortName + "。")
          }
        }
        if !shortcuts.isEmpty {
          Divider().padding(.vertical, 2)
          ForEach(shortcuts) { model in device(model).disabled(locked) }
        }
      }
      .buttonStyle(MenuPress()).padding(10).frame(width: 296)
    }

    private func icon(_ name: String, _ label: String, _ action: @escaping () -> Void) -> some View
    {
      Button(action: action) {
        Image(systemName: name).foregroundStyle(.secondary).frame(width: 28, height: 28)
      }.help(label).accessibilityLabel(label)
    }

    private func device(_ model: Headphone) -> some View {
      let link = links[model] ?? .unchecked
      let outputs = state.outputs.filter { $0.headphone == model }
      return HStack(spacing: 9) {
        Image(systemName: model.symbol).frame(width: 18).foregroundStyle(.secondary)
        Text(model.rawValue).fontWeight(.medium)
        Spacer()
        if let output = outputs.first(where: state.canChoose) {
          action("切换") {
            expanded = false
            choose(output)
          }
        } else if outputs.isEmpty && (link == .paired || link == .unchecked) {
          action(link == .unchecked ? "检查蓝牙" : "连接") { connect(model) }
        } else {
          Text(outputs.isEmpty ? link.title : "请检查输出").font(.caption).foregroundStyle(.secondary)
        }
      }.padding(.horizontal, 9).frame(minHeight: 32)
        .accessibilityElement(children: .contain)
    }

    private func modeList<M: Hashable>(
      _ status: ModeRead<M>, choices: [M], symbol: @escaping (M) -> String,
      select: @escaping (M) -> Void
    ) -> some View {
      VStack(alignment: .leading, spacing: 1) {
        switch status {
        case .idle, .failure:
          if case .failure(let message) = status { notice(message) }
          action(status.title, perform: read)
        case .readOnly: notice("当前固件仅支持读取。")
        case .result: EmptyView()
        default: notice(status.title)
        }
        ForEach(choices, id: \.self) { mode in
          let selected = status.confirmed == mode
          row(
            mode.rawValue, symbol: symbol(mode), selected: selected,
            enabled: status.canChange && !selected
          ) { select(mode) }
        }
      }
    }

    private func symbol(_ output: Output?) -> String {
      if output?.matchesClip == true { return "earbuds" }
      return output?.bluetooth == true ? "headphones" : "speaker.wave.2.fill"
    }

    private var choices: some View {
      VStack(spacing: 1) {
        ForEach(state.outputs, id: \.routeID) { output in
          row(
            output.name, symbol: symbol(output), selected: output.current,
            enabled: state.canChoose(output)
          ) {
            expanded = false
            choose(output)
          }.help(output.name)
        }
      }.disabled(locked)
    }

    private func notice(_ text: String) -> some View {
      Text(text).font(.callout).foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true).padding(8)
    }

    private func row(
      _ title: String, symbol: String, selected: Bool, enabled: Bool,
      perform: @escaping () -> Void
    ) -> some View {
      Button(action: perform) {
        HStack(spacing: 9) {
          Image(systemName: symbol).frame(width: 18).accessibilityHidden(true)
          Text(title).lineLimit(1).truncationMode(.middle)
          Spacer()
          if selected {
            Image(systemName: "checkmark").fontWeight(.semibold).accessibilityHidden(true)
          }
        }.padding(.horizontal, 10).frame(height: 32)
          .foregroundStyle(selected ? Color.accentColor : enabled ? .primary : .secondary)
          .background(
            Color.accentColor.opacity(selected ? 0.11 : 0), in: RoundedRectangle(cornerRadius: 8))
      }.disabled(!enabled).accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func action(_ title: String, perform: @escaping () -> Void) -> some View {
      Button(action: perform) {
        Text(title).fontWeight(.medium).foregroundStyle(Color.accentColor)
          .padding(.horizontal, 10).frame(height: 26)
          .background(Color.accentColor.opacity(0.1), in: Capsule())
      }
    }
  }

  extension NoiseMode {
    var symbol: String {
      switch self {
      case .cancelling: "waveform.slash"
      case .ambient: "ear"
      case .off: "circle"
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
