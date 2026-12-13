import SwiftUI

enum PanelLayout: CaseIterable {
  case grid, list, compact, menu
}

private let ink = Color(red: 0.12, green: 0.11, blue: 0.21)
private let violet = Color(red: 0.32, green: 0.22, blue: 0.73)
private let muted = Color(red: 0.34, green: 0.33, blue: 0.43)

private struct Press: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.opacity(configuration.isPressed ? 0.65 : 1).contentShape(Rectangle())
  }
}

struct Panel: View {
  typealias PhoneModeAction = (status: HeadsetRead, read: () -> Void)

  var state: ClipState
  var layout: PanelLayout
  var refresh: () -> Void
  var select: (Mode) -> Void
  var readMode: (() -> Void)? = nil
  var phoneMode: PhoneModeAction? = nil
  var phoneStatus: PhoneStatus = .idle
  var readDetails: (() -> Void)? = nil
  @State private var refreshed = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    VStack(spacing: 0) {
      if layout != .menu {
        HStack(spacing: 9) {
          Image(systemName: "waveform").font(.title2.bold()).foregroundStyle(violet)
            .accessibilityHidden(true)
          Text("Sonique").font(.system(.title2, design: .rounded, weight: .bold))
          Spacer()
          Button {
            refresh()
            refreshed = true
          } label: {
            Image(systemName: refreshed ? "checkmark" : "arrow.clockwise")
              .font(.body.bold()).foregroundStyle(violet)
              .frame(width: 44, height: 44).background(.white.opacity(0.85), in: Circle())
          }
          .accessibilityLabel(refreshed ? "已刷新音频输出" : "刷新音频输出")
          .task(id: refreshed) {
            guard refreshed else { return }
            try? await Task.sleep(for: .seconds(1))
            refreshed = false
          }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
      }
      if layout == .grid {
        ClipArt().padding(.top, 12).padding(.bottom, 8)
      }
      VStack(alignment: layout == .grid ? .center : .leading, spacing: 9) {
        if layout == .menu {
          HStack {
            Text("LinkBuds Clip").font(.system(.title, design: .rounded, weight: .bold))
              .accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
              refresh()
              if state.detection == .current || state.detection == .available { readMode?() }
            } label: {
              Image(systemName: "arrow.clockwise").font(.body.bold()).foregroundStyle(violet)
                .frame(width: 34, height: 34).background(.white.opacity(0.85), in: Circle())
            }.accessibilityLabel("刷新音频输出和音效").disabled(state.headset.pending)
          }
        } else {
          Text("LinkBuds Clip").font(.system(.largeTitle, design: .rounded, weight: .bold))
            .accessibilityAddTraits(.isHeader)
        }
        HStack(spacing: 7) {
          Circle().fill(statusColor).frame(width: 8, height: 8).accessibilityHidden(true)
          Text(state.detection.title).font(.body.weight(.medium))
        }
        if let hint = state.detection.hint {
          Text(hint).font(.subheadline).foregroundStyle(muted)
        }
      }
      .multilineTextAlignment(layout == .grid ? .center : .leading)
      .frame(maxWidth: .infinity, alignment: layout == .grid ? .center : .leading)
      .padding(.top, layout == .grid || layout == .menu ? 0 : 24)
      if let readDetails, state.detection == .current {
        Button(action: readDetails) {
          HStack(spacing: 8) {
            if phoneStatus == .reading {
              ProgressView().controlSize(.small)
            } else {
              Image(systemName: phoneStatus == .idle ? "battery.75percent" : "arrow.clockwise")
                .accessibilityHidden(true)
            }
            Text(phoneStatus.title).multilineTextAlignment(.center)
          }.font(.subheadline.weight(.medium)).foregroundStyle(violet)
            .padding(.horizontal, 18).frame(minHeight: 44)
            .background(.white.opacity(0.9), in: Capsule())
        }
        .accessibilityHint("读取耳机电量和固件版本")
        .padding(.top, 12).disabled(phoneStatus == .reading || phoneMode?.status.pending == true)
        if case .unavailable(let reason) = phoneStatus {
          Text(reason).font(.footnote).foregroundStyle(muted).multilineTextAlignment(.center)
            .padding(.top, 6)
        }
      }
      if let read = phoneMode?.read ?? readMode,
        state.detection == .current || (readMode != nil && state.detection == .available)
      {
        let status = phoneMode?.status ?? state.headset
        if layout == .menu && (status.pending || status.confirmed != nil) {
          HStack(spacing: 7) {
            if status.pending { ProgressView().controlSize(.small) }
            Text(status.title).font(.subheadline.weight(.medium)).foregroundStyle(violet)
            Spacer()
          }.padding(.top, 8)
        } else {
          Button(action: read) {
            HStack(spacing: 7) {
              Image(systemName: status == .idle || phoneMode != nil ? "earbuds" : "arrow.clockwise")
                .accessibilityHidden(true)
              Text(phoneMode == nil ? status.title : status.phoneTitle)
            }
            .font(.body.weight(.medium))
            .foregroundStyle(violet)
            .padding(.horizontal, 16).frame(minHeight: phoneMode == nil ? 38 : 44)
            .background(.white.opacity(0.9), in: Capsule())
          }
          .disabled(status.pending)
          .accessibilityHint("从耳机重新读取音效")
          .padding(.top, 12)
        }
        if case .failure(let message) = status {
          Text(message).font(.subheadline).foregroundStyle(muted)
            .multilineTextAlignment(.center).padding(.top, 6)
        }
      }
      if layout != .menu {
        ViewThatFits(in: .horizontal) {
          HStack {
            previewTitle.fixedSize()
            Spacer(minLength: 10)
            previewNotice.fixedSize()
          }
          VStack(alignment: .leading, spacing: 5) {
            previewTitle
            previewNotice
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, layout == .compact || readMode != nil || phoneMode != nil ? 24 : 38)
        .padding(.bottom, 14)
      } else {
        if case .readOnly = state.headset {
          Text(modeHint).font(.footnote).foregroundStyle(muted)
        }
        Color.clear.frame(height: 16)
      }
      VStack(spacing: 12) {
        switch layout {
        case .grid, .menu:
          HStack(spacing: 12) {
            tile(.standard)
            tile(.background)
          }
          HStack(spacing: 12) {
            tile(.voice)
            tile(.leakage)
          }
        case .list:
          ForEach(Mode.allCases, id: \.self) { tile($0) }
        case .compact:
          HStack(spacing: 8) {
            ForEach(Mode.allCases, id: \.self) { tile($0) }
          }
        }
      }
    }
    .padding(.horizontal, layout == .compact || layout == .menu ? 16 : 24)
    .padding(.top, 16).padding(.bottom, layout == .menu ? 12 : 26)
    .foregroundStyle(ink).buttonStyle(Press())
  }

  static var backdrop: some View {
    LinearGradient(
      colors: [
        Color(red: 0.91, green: 0.9, blue: 1),
        Color(red: 0.96, green: 0.96, blue: 0.99),
      ],
      startPoint: .top, endPoint: .center)
  }

  private var statusColor: Color {
    switch state.detection {
    case .current: Color(red: 0, green: 0.47, blue: 0.32)
    case .available: violet
    case .failed: .red
    default: muted
    }
  }

  private var previewOnly: Bool { readMode == nil && phoneMode == nil }
  private var headset: HeadsetRead { phoneMode?.status ?? state.headset }

  private var previewTitle: some View {
    Text(previewOnly ? "音效预览" : "耳机音效").font(.headline).accessibilityAddTraits(.isHeader)
  }

  private var previewNotice: some View {
    Text(modeHint).font(.footnote).foregroundStyle(muted)
  }

  private var modeHint: String {
    guard !previewOnly else { return "仅演示操作，不改变耳机音效" }
    if state.detection != .available && state.detection != .current { return "请先连接耳机" }
    switch headset {
    case .result: return "点按即可切换"
    case .switching: return "正在确认耳机设置"
    case .readOnly: return "当前固件仅支持读取"
    default: return "读取后可切换"
    }
  }

  private func tile(_ mode: Mode) -> some View {
    let selected = (previewOnly ? state.preview : headset.confirmed) == mode
    let layoutAxis =
      layout == .list
      ? AnyLayout(HStackLayout(spacing: 16))
      : AnyLayout(VStackLayout(spacing: layout == .menu ? 7 : 14))
    return Button {
      withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) { select(mode) }
    } label: {
      layoutAxis {
        ModeWave(mode: mode).foregroundStyle(selected ? .white : violet)
        Text(mode.rawValue).font(layout == .compact ? .footnote.bold() : .body.bold())
          .foregroundStyle(selected ? Color.white : ink)
        if layout == .list {
          Spacer(minLength: 0)
          if selected {
            Image(systemName: "checkmark.circle.fill").font(.footnote.bold())
              .foregroundStyle(.white).accessibilityHidden(true)
          }
        }
      }
      .padding(.vertical, layout == .grid ? 26 : layout == .menu ? 13 : 18)
      .padding(.horizontal, layout == .list ? 20 : 2)
      .frame(maxWidth: .infinity)
      .background(selected ? violet : Color.white, in: RoundedRectangle(cornerRadius: 21))
      .overlay(alignment: .topTrailing) {
        if selected && layout != .list {
          Image(systemName: "checkmark.circle.fill").font(.footnote.bold())
            .foregroundStyle(.white).padding(layout == .compact ? 5 : 12)
            .accessibilityHidden(true)
        }
      }
    }
    .disabled(!previewOnly && (!headset.canChange || (phoneMode != nil && selected)))
    .opacity(!previewOnly && headset.confirmed == nil ? 0.62 : 1)
    .accessibilityLabel(previewOnly ? mode.rawValue + "，操作预览" : mode.rawValue)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

private struct ModeWave: View {
  let mode: Mode

  var body: some View {
    HStack(spacing: 3) {
      ForEach(heights.indices, id: \.self) { index in
        Capsule().frame(width: 3.5, height: heights[index])
      }
    }
    .frame(height: 32).accessibilityHidden(true)
  }

  private var heights: [CGFloat] {
    switch mode {
    case .standard: [6, 14, 22, 31, 22, 14, 6]
    case .background: [7, 12, 16, 11, 7, 12, 16]
    case .voice: [8, 19, 10, 31, 15, 25, 8]
    case .leakage: [30, 24, 18, 12, 9, 6, 4]
    }
  }
}

#if os(macOS)
  struct QuickPanel: View {
    let state: ClipState
    let refresh: () -> Void
    let read: () -> Void
    let select: (Mode) -> Void
    let showWindow: () -> Void
    let quit: () -> Void

    var body: some View {
      VStack(spacing: 0) {
        Panel(state: state, layout: .menu, refresh: refresh, select: select, readMode: read)
        HStack {
          Button(action: showWindow) {
            Label("打开 Sonique", systemImage: "macwindow").foregroundStyle(violet)
              .frame(minHeight: 32).padding(.horizontal, 4)
          }
          Spacer()
          Button(action: quit) {
            Label("退出", systemImage: "power").foregroundStyle(muted)
              .frame(minHeight: 32).padding(.horizontal, 4)
          }.disabled(state.headset.pending)
        }.padding(.horizontal, 16).padding(.bottom, 10)
          .buttonStyle(Press()).font(.body.weight(.medium))
      }
    }
  }
#endif
