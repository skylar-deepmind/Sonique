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
    let link: ClipLink
    let progress: String?
    let error: String?
    let refresh: () -> Void
    let read: () -> Void
    let select: (Mode) -> Void
    let connect: () -> Void
    let choose: (Output) -> Void
    let quit: () -> Void
    @State var expanded = false

    private var hint: String? {
      if state.detection == .failed { return "无法读取输出，请刷新。" }
      if state.routeIDs.count > 1 || link == .multiple { return "请在「系统设置 → 蓝牙」中确认耳机。" }
      if link == .denied { return "请在「系统设置 → 隐私与安全性 → 蓝牙」允许访问。" }
      if state.detection == .missing {
        if link == .connected { return "Clip 暂不可用，请在「系统设置 → 蓝牙」中检查 Clip。" }
        if link == .missing { return "请在「系统设置 → 蓝牙」中连接 Clip。" }
      }
      if state.detection == .available && target == nil { return "请在「系统设置 → 声音」中检查输出。" }
      if state.detection == .current && link != .connected && link != .unchecked {
        return "请在「系统设置 → 蓝牙」中检查 Clip。"
      }
      return nil
    }

    private var target: Output? {
      state.outputs.first { $0.matchesClip && state.canChoose($0) }
    }

    var body: some View {
      VStack(alignment: .leading, spacing: 4) {
        HStack {
          Text("声音输出").font(.headline).accessibilityAddTraits(.isHeader)
          Spacer()
          Button(action: refresh) {
            Image(systemName: "arrow.clockwise").frame(width: 26, height: 26)
          }.help("刷新音频输出和音效").accessibilityLabel("刷新音频输出和音效")
            .disabled(state.headset.pending || progress != nil)
        }.padding(.leading, 8)
        Group {
          Button {
            expanded.toggle()
          } label: {
            HStack(spacing: 10) {
              let current = state.outputs.first(where: \.current)
              Image(systemName: symbol(current)).font(.system(size: 15, weight: .medium))
                .foregroundStyle(.white).frame(width: 32, height: 32)
                .background(current == nil ? Color.secondary : Color.accentColor, in: Circle())
                .accessibilityHidden(true)
              VStack(alignment: .leading, spacing: 2) {
                Text(state.currentName ?? (state.detection == .checking ? "正在检查…" : "未检测到输出"))
                  .fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                if state.detection == .current {
                  Text(link.title).font(.caption).foregroundStyle(.secondary)
                }
              }
              Spacer(minLength: 4)
              Image(systemName: expanded ? "chevron.up" : "chevron.down")
                .font(.caption.bold()).foregroundStyle(.secondary)
            }.padding(8)
          }.disabled(state.outputs.isEmpty)
            .accessibilityHint(expanded ? "收起输出列表" : "更改 Mac 默认音频输出")
          if expanded {
            if state.outputs.count > 4 {
              ScrollView { choices }.frame(height: 132)
            } else {
              choices
            }
          }
          if state.detection != .current && state.detection != .failed
            && state.detection != .checking && !(expanded && target != nil)
          {
            HStack {
              VStack(alignment: .leading, spacing: 2) {
                Text("LinkBuds Clip").fontWeight(.medium)
                Text(link.title).font(.caption).foregroundStyle(.secondary)
              }
              Spacer()
              if progress == nil {
                if let target {
                  action("切到 Clip") { choose(target) }
                } else if state.detection == .missing && (link == .paired || link == .unchecked) {
                  action(link == .unchecked ? "检查蓝牙" : "连接 Clip", perform: connect)
                }
              }
            }.padding(8)
          }
        }.disabled(progress != nil || state.headset.changing)
        if let message = progress ?? error ?? hint { notice(message) }
        if state.detection == .current && state.routeIDs.count == 1 && progress == nil
          && (link == .connected || link == .unchecked)
        {
          modes
        }
        Divider().padding(.vertical, 2)
        Button(action: quit) {
          HStack {
            Text("退出 Sonique")
            Spacer()
            Image(systemName: "power").foregroundStyle(.secondary)
          }.padding(.horizontal, 8).frame(height: 26)
        }.disabled(state.headset.pending || progress != nil)
      }
      .buttonStyle(MenuPress()).padding(10).frame(width: 296)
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
      }
    }

    private var modes: some View {
      VStack(alignment: .leading, spacing: 1) {
        HStack {
          Text("耳机音效").fontWeight(.semibold).accessibilityAddTraits(.isHeader)
          Spacer()
          switch state.headset {
          case .idle, .failure: action(state.headset.title, perform: read)
          case .readOnly: Text("当前固件仅支持读取").foregroundStyle(.secondary)
          case .result: EmptyView()
          default: Text(state.headset.title).foregroundStyle(.secondary)
          }
        }.padding(.horizontal, 8).frame(minHeight: 28)
        if case .failure(let message) = state.headset { notice(message) }
        ForEach(Mode.allCases, id: \.self) { mode in
          let selected = state.headset.confirmed == mode
          row(
            mode.rawValue, symbol: mode.symbol, selected: selected,
            enabled: state.headset.canChange && !selected
          ) { select(mode) }
        }
      }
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
