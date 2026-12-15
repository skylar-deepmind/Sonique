import SwiftUI

enum PanelLayout: CaseIterable {
  case grid, list, compact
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

  struct PhoneConnection {
    let handoff: PhoneHandoff
    let configured: Bool
    let connect: () -> Void
    let configure: () -> Void
  }

  var state: ClipState
  var layout: PanelLayout
  var refresh: () -> Void
  var select: (Mode) -> Void
  var phoneMode: PhoneModeAction? = nil
  var connection: PhoneConnection? = nil
  var phoneStatus: PhoneStatus = .idle
  var readDetails: (() -> Void)? = nil
  @State private var refreshed = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 9) {
        Image(systemName: "waveform").font(.title2.bold()).foregroundStyle(violet)
          .accessibilityHidden(true)
        Text("Sonique").font(.system(.title2, design: .rounded, weight: .bold))
        Spacer()
        if let connection, connection.configured {
          Button(action: connection.configure) {
            Image(systemName: "slider.horizontal.3").font(.body.bold()).foregroundStyle(violet)
              .frame(width: 44, height: 44).background(.white.opacity(0.85), in: Circle())
          }
          .accessibilityLabel("一键连接设置")
          .disabled(headset.pending || connection.handoff.request != nil)
        }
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
      if layout == .grid {
        ClipArt().scaleEffect(readDetails == nil ? 1 : 0.8).frame(
          maxHeight: readDetails == nil ? nil : 105
        )
        .padding(.top, 12).padding(.bottom, 8)
      }
      VStack(alignment: layout == .grid ? .center : .leading, spacing: 9) {
        Text("LinkBuds Clip").font(.system(.largeTitle, design: .rounded, weight: .bold))
          .accessibilityAddTraits(.isHeader)
        routeStatus
      }
      .multilineTextAlignment(layout == .grid ? .center : .leading)
      .frame(maxWidth: .infinity, alignment: layout == .grid ? .center : .leading)
      .padding(.top, layout == .grid ? 0 : 24)
      if let (status, read) = phoneMode, state.singleClipOutput {
        Button(action: read) {
          HStack(spacing: 7) {
            Image(systemName: "earbuds")
              .accessibilityHidden(true)
            Text(status.phoneTitle)
          }
          .font(.body.weight(.medium))
          .foregroundStyle(violet)
          .padding(.horizontal, 16).frame(minHeight: 44)
          .background(.white.opacity(0.9), in: Capsule())
        }
        .disabled(status.pending)
        .accessibilityHint("从耳机重新读取音效")
        .padding(.top, 12)
        if case .failure(let message) = status {
          Text(message).font(.subheadline).foregroundStyle(muted)
            .multilineTextAlignment(.center).padding(.top, 6)
        }
      }
      if let readDetails, state.singleClipOutput {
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
      .padding(.top, layout == .compact || phoneMode != nil ? 24 : 38)
      .padding(.bottom, 14)
      VStack(spacing: 12) {
        switch layout {
        case .grid:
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
    .padding(.horizontal, layout == .compact ? 16 : 24)
    .padding(.top, 16).padding(.bottom, 26)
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

  private var routeStatus: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 3) {
          Text("当前输出").font(.subheadline).foregroundStyle(muted)
          Text(state.currentName ?? (state.detection == .checking ? "正在检查…" : "未检测到"))
            .font(.headline).fixedSize(horizontal: false, vertical: true)
        }.accessibilityElement(children: .combine)
        Spacer(minLength: 0)
        Group {
          #if os(iOS)
            PhoneRoutePicker(refresh: refresh)
          #else
            Image(systemName: "airplayaudio").font(.title2).foregroundStyle(.white)
          #endif
        }
        .frame(width: 48, height: 48).background(violet, in: Circle())
        .disabled(headset.changing || connection?.handoff.request != nil)
        .opacity(headset.changing || connection?.handoff.request != nil ? 0.5 : 1)
      }.padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 10)
        .background(.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 21))
      if let connection, state.detection == .missing || state.detection == .available {
        let waiting = connection.handoff.request != nil
        Button(action: connection.configured ? connection.connect : connection.configure) {
          HStack(spacing: 8) {
            if waiting {
              ProgressView().tint(.white)
            } else {
              Image(systemName: "earbuds").accessibilityHidden(true)
            }
            Text(waiting ? "正在确认输出…" : connection.configured ? "连接 Clip" : "设置一键连接")
          }
          .font(.headline).foregroundStyle(.white)
          .padding(.horizontal, 12).padding(.vertical, 5)
          .frame(maxWidth: .infinity, minHeight: 50).background(violet, in: Capsule())
        }
        .disabled(waiting || headset.pending)
        .accessibilityHint(connection.configured ? "运行 Sonique Clip 快捷指令" : "查看首次设置步骤")
        if let failure = connection.handoff.failure {
          Text(failure.message).font(.subheadline).foregroundStyle(muted)
            .fixedSize(horizontal: false, vertical: true)
        } else if !connection.configured {
          Text("用快捷指令切换播放设备，只需设置一次。").font(.footnote).foregroundStyle(muted)
        }
      } else if let hint = state.phoneOutputHint {
        Text(hint).font(.subheadline).foregroundStyle(muted)
          .fixedSize(horizontal: false, vertical: true)
      } else if let connection, state.singleClipOutput, !connection.configured {
        Button(action: connection.configure) {
          Label("设置一键连接", systemImage: "bolt.fill")
            .font(.subheadline.weight(.medium)).foregroundStyle(violet)
            .frame(maxWidth: .infinity, minHeight: 44)
        }.disabled(headset.pending)
      }
    }.multilineTextAlignment(.leading)
  }

  private var previewOnly: Bool { phoneMode == nil }
  private var headset: HeadsetRead { phoneMode?.status ?? state.headset }

  private var previewTitle: some View {
    Text(previewOnly ? "音效预览" : "耳机音效").font(.headline).accessibilityAddTraits(.isHeader)
  }

  private var previewNotice: some View {
    Text(modeHint).font(.footnote).foregroundStyle(muted)
  }

  private var modeHint: String {
    guard !previewOnly else { return "仅演示操作，不改变耳机音效" }
    if state.detection != .current { return "请先将输出切到 Clip" }
    if !state.singleClipOutput { return "请只选择 Clip" }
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
      : AnyLayout(VStackLayout(spacing: 14))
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
      .padding(.vertical, layout == .grid ? 26 : 18)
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
    .disabled(
      !previewOnly
        && (!state.singleClipOutput || !headset.canChange || (phoneMode != nil && selected))
    )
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

struct PhoneConnectionSetup: View {
  let configured: Bool
  let enable: (Bool) -> Void
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL
  @State private var unavailable = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        HStack {
          Text("一键连接 Clip").font(.title2.bold()).accessibilityAddTraits(.isHeader)
          Spacer()
          Button {
            dismiss()
          } label: {
            Image(systemName: "xmark").font(.body.bold()).foregroundStyle(violet)
              .frame(width: 44, height: 44).background(.white, in: Circle())
          }.accessibilityLabel("关闭")
        }
        Text("设置好后，点「连接 Clip」就能向系统请求切换。过程中可能短暂打开「快捷指令」。")
          .foregroundStyle(muted)
        VStack(alignment: .leading, spacing: 16) {
          step(1, "先在「设置 → 蓝牙」连接 Clip，再新建一条快捷指令。")
          step(2, "添加「更改播放位置」。点「iPhone」，改为 LinkBuds Clip。")
          step(3, "只保留这一个操作。将指令命名为以下名称，保存后回到这里。")
          Text(PhoneHandoff.name).font(.title3.bold()).textSelection(.enabled)
            .foregroundStyle(violet).frame(maxWidth: .infinity).padding(10)
            .background(violet.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        }.padding(18).background(.white, in: RoundedRectangle(cornerRadius: 22))
        Button {
          unavailable = false
          openURL(configured ? PhoneHandoff.edit : PhoneHandoff.create) { opened in
            unavailable = !opened
          }
        } label: {
          Label(configured ? "检查快捷指令" : "新建快捷指令", systemImage: "arrow.up.forward.app")
            .font(.headline).foregroundStyle(violet)
            .frame(maxWidth: .infinity, minHeight: 48).background(.white, in: Capsule())
        }
        if unavailable {
          Text(PhoneHandoff.Failure.unavailable.message).font(.subheadline).foregroundStyle(muted)
        }
        Button {
          enable(!configured)
          dismiss()
        } label: {
          Text(configured ? "停用一键连接" : "已设置，启用一键连接")
            .font(.headline).foregroundStyle(configured ? violet : .white)
            .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 50)
            .background(configured ? Color.clear : violet, in: Capsule())
        }
        Text("连接失败时，可在「设置 → 蓝牙」中点 Clip。")
          .font(.footnote).foregroundStyle(muted)
      }.padding(22)
    }
    .foregroundStyle(ink).buttonStyle(Press()).background(Panel.backdrop.ignoresSafeArea())
  }

  private func step(_ number: Int, _ text: String) -> some View {
    HStack(alignment: .top, spacing: 12) {
      Text(String(number)).font(.subheadline.bold()).foregroundStyle(.white)
        .frame(width: 26, height: 26).background(violet, in: Circle())
      Text(text).fixedSize(horizontal: false, vertical: true)
    }.accessibilityElement(children: .combine)
  }
}
