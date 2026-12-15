import SwiftUI

private let ink = Color.primary
private let violet = Color.indigo
private let muted = Color.secondary

private struct Press: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.opacity(configuration.isPressed ? 0.65 : 1).contentShape(Rectangle())
  }
}

struct Panel: View {
  typealias PhoneModeAction = (status: HeadsetRead, read: () -> Void)

  struct PhoneConnection {
    let handoff: PhoneHandoff
    let configured: (Headphone) -> Bool
    let connect: (Headphone) -> Void
    let configure: (Headphone) -> Void
  }

  var state: ClipState
  var refresh: () -> Void
  var select: (Mode) -> Void
  var phoneMode: PhoneModeAction? = nil
  var connection: PhoneConnection? = nil
  var phoneStatus: PhoneStatus = .idle
  var readDetails: (() -> Void)? = nil
  @Environment(\.dynamicTypeSize) private var typeSize
  @State private var refreshed = false
  private var busy: Bool { connection?.handoff.request != nil || phoneMode?.status.pending == true }

  static var backdrop: Color {
    #if os(iOS)
      Color(uiColor: .systemBackground)
    #else
      Color(nsColor: .windowBackgroundColor)
    #endif
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack {
        Image(systemName: "waveform").foregroundStyle(violet).accessibilityHidden(true)
        Text("Sonique").font(.headline)
        Spacer()
        Button {
          refresh()
          refreshed = true
        } label: {
          Image(systemName: refreshed ? "checkmark" : "arrow.clockwise")
            .frame(width: 44, height: 44)
        }.accessibilityLabel("刷新音频输出").disabled(busy)
          .task(id: refreshed) {
            guard refreshed else { return }
            try? await Task.sleep(for: .seconds(1))
            refreshed = false
          }
      }
      VStack(spacing: 14) {
        HStack(spacing: 10) {
          VStack(alignment: .leading, spacing: 5) {
            Text("当前输出").font(.subheadline).foregroundStyle(muted)
            Text(state.currentName ?? (state.detection == .checking ? "正在检查…" : "未检测到输出"))
              .font(.title2.bold()).fixedSize(horizontal: false, vertical: true)
          }.accessibilityElement(children: .combine)
          Spacer(minLength: 0)
          Group {
            #if os(iOS)
              PhoneRoutePicker(refresh: refresh)
            #else
              Image(systemName: "airplayaudio").font(.title2).foregroundStyle(.white)
            #endif
          }.frame(width: 46, height: 46).background(violet, in: Circle()).disabled(busy)
        }
        if state.currentOutput != nil {
          HStack(spacing: 12) {
            Image(systemName: "speaker.fill")
            #if targetEnvironment(simulator)
              Text("请在真机上调节音量").font(.footnote).frame(maxWidth: .infinity)
            #elseif os(iOS)
              PhoneVolume().frame(maxWidth: .infinity).frame(height: 32)
            #else
              // Synthetic volume appears only in the Mac layout test.
              GeometryReader { bounds in
                ZStack(alignment: .leading) {
                  Capsule().fill(.secondary.opacity(0.2))
                  Capsule().fill(violet).frame(width: bounds.size.width * 0.4)
                }
              }.frame(height: 5)
            #endif
            Image(systemName: "speaker.wave.3.fill")
          }.font(.callout).foregroundStyle(muted).frame(minHeight: 44)
        }
      }.padding(18).background(.indigo.opacity(0.07), in: RoundedRectangle(cornerRadius: 22))
      if let connection {
        VStack(alignment: .leading, spacing: 6) {
          ForEach(Headphone.allCases) { model in
            device(model, connection)
          }
          if let failure = connection.handoff.failure {
            Text(failure.message).font(.footnote).foregroundStyle(muted)
          } else if let hint = state.phoneOutputHint {
            Text(hint).font(.footnote).foregroundStyle(muted)
          }
        }
      }
      if state.singleClipOutput {
        if let (status, read) = phoneMode {
          Divider()
          Button(action: read) {
            Label(status.phoneTitle, systemImage: "waveform")
              .font(.body.weight(.medium)).foregroundStyle(violet).frame(minHeight: 44)
          }.disabled(busy)
          if case .failure(let message) = status {
            Text(message).font(.subheadline).foregroundStyle(muted)
          }
          if status.confirmed != nil {
            if case .readOnly = status { Text("当前固件仅支持读取").foregroundStyle(muted) }
            VStack(spacing: 4) {
              ForEach(Mode.allCases, id: \.self) { mode in
                let selected = status.confirmed == mode
                Button {
                  select(mode)
                } label: {
                  HStack {
                    Text(mode.rawValue)
                    Spacer()
                    if selected { Image(systemName: "checkmark") }
                  }.padding(.horizontal, 14).frame(minHeight: 48)
                    .foregroundStyle(selected ? violet : ink)
                    .background(
                      .indigo.opacity(selected ? 0.10 : 0), in: RoundedRectangle(cornerRadius: 12))
                }.disabled(busy || selected || !status.canChange)
                  .accessibilityAddTraits(selected ? .isSelected : [])
              }
            }
          }
        }
        if let readDetails {
          Button(action: readDetails) {
            Label(phoneStatus.title, systemImage: "battery.75percent")
              .font(.subheadline).foregroundStyle(muted).frame(minHeight: 44)
          }.disabled(busy || phoneStatus == .reading)
          if case .unavailable(let reason) = phoneStatus {
            Text(reason).font(.footnote).foregroundStyle(muted)
          }
        }
      }
    }.padding(.horizontal, 22).padding(.vertical, 16).foregroundStyle(ink)
      .buttonStyle(Press())
  }

  private func device(_ model: Headphone, _ connection: PhoneConnection) -> some View {
    let current = state.currentHeadphone == model
    let configured = connection.configured(model)
    let waiting = connection.handoff.request?.model == model
    let vertical = typeSize >= .xxLarge
    let layout =
      vertical
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
      : AnyLayout(HStackLayout(spacing: 10))
    return layout {
      HStack(spacing: 10) {
        Image(systemName: model.symbol).font(.system(size: 19)).frame(width: 24)
          .foregroundStyle(current ? violet : muted).accessibilityHidden(true)
        Text(model.rawValue).font(.body.weight(.medium)).fixedSize(
          horizontal: false, vertical: true)
      }
      if !vertical { Spacer(minLength: 0) }
      HStack(spacing: 6) {
        if current {
          Image(systemName: "checkmark").foregroundStyle(violet).accessibilityLabel("当前输出")
        } else if waiting {
          ProgressView().accessibilityLabel("正在确认输出")
        } else if configured {
          Button {
            connection.connect(model)
          } label: {
            Text("连接").font(.subheadline.bold()).foregroundStyle(violet)
              .padding(.horizontal, 12).padding(.vertical, 7)
              .background(.indigo.opacity(0.1), in: Capsule()).frame(minHeight: 44)
          }.accessibilityLabel("连接 " + model.shortName)
        }
        Button {
          connection.configure(model)
        } label: {
          if configured {
            Image(systemName: "ellipsis.circle").foregroundStyle(muted).frame(width: 44, height: 44)
          } else {
            Text("设置连接").foregroundStyle(violet).font(.subheadline).frame(minHeight: 44)
          }
        }.accessibilityLabel(model.shortName + " 一键连接设置")
      }.padding(.leading, vertical ? 34 : 0)
    }.frame(minHeight: 54).disabled(busy)
  }
}

struct PhoneConnectionSetup: View {
  let model: Headphone
  let configured: Bool
  let enable: (Bool) -> Void
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL
  @State private var unavailable = false

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        HStack {
          Text("一键连接 " + model.shortName).font(.title2.bold()).accessibilityAddTraits(.isHeader)
          Spacer()
          Button {
            dismiss()
          } label: {
            Image(systemName: "xmark").font(.body.bold()).foregroundStyle(violet)
              .frame(width: 44, height: 44).background(.indigo.opacity(0.07), in: Circle())
          }.accessibilityLabel("关闭")
        }
        Text("设置好后，点「连接」就能向系统请求切换。过程中可能短暂打开「快捷指令」。")
          .foregroundStyle(muted)
        VStack(alignment: .leading, spacing: 16) {
          step(1, "先在「设置 → 蓝牙」连接 \(model.shortName)，再新建一条快捷指令。")
          step(2, "添加「更改播放位置」。点「iPhone」，改为 \(model.rawValue)。")
          step(3, "只保留这一个操作。将指令命名为以下名称，保存后回到这里。")
          Text(PhoneHandoff.name(model)).font(.title3.bold()).textSelection(.enabled)
            .foregroundStyle(violet).frame(maxWidth: .infinity).padding(10)
            .background(violet.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
        }.padding(18).background(.indigo.opacity(0.07), in: RoundedRectangle(cornerRadius: 22))
        Button {
          unavailable = false
          openURL(configured ? PhoneHandoff.edit(model) : PhoneHandoff.create) { opened in
            unavailable = !opened
          }
        } label: {
          Label(configured ? "检查快捷指令" : "新建快捷指令", systemImage: "arrow.up.forward.app")
            .font(.headline).foregroundStyle(violet)
            .frame(maxWidth: .infinity, minHeight: 48).background(
              .indigo.opacity(0.07), in: Capsule())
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
        Text("连接失败时，可在「设置 → 蓝牙」中点 \(model.rawValue)。")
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
