#if os(macOS)
  import AppKit
  import SwiftUI
  import Testing
  @testable import SoniqueKit

  @Test @MainActor func renderLayouts() throws {
    let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
      .appendingPathComponent(".build/previews")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var mobileCases: [(PanelLayout, String, HeadsetRead?)] = [
      (.grid, "phone", nil),
      (.grid, "phone-read", .readOnly(.voice)),
      (.grid, "phone-live", .result(.background)),
      (.list, "phone-switch", .switching(.leakage)),
      (.grid, "phone-unconfirmed", .failure("未能确认切换，耳机音效可能已变化。请重新读取。")),
      (.list, "phone-large", .loading),
      (.compact, "phone-retry", .failure("未找到音效服务。若耳机还连着其他设备，可断开那边的连接后重试。")),
    ]
    #if DEBUG
      mobileCases += [
        (.grid, "phone-input-early", .failure(PhoneReadFailure.earlyInput.message)),
        (.list, "phone-input-mixed", .failure(PhoneReadFailure.mixedInput.message)),
        (.compact, "phone-input-other", .failure(PhoneReadFailure.otherFrames.message)),
        (.grid, "phone-query-partial", .failure(PhoneReadFailure.pendingQuery(4).message)),
        (.list, "phone-query-timeout", .failure(PhoneReadFailure.noReply(4).message)),
        (.grid, "phone-query-ack", .failure(PhoneReadFailure.noReply(4, .acknowledgement).message)),
        (
          .compact, "phone-query-fragment",
          .failure(PhoneReadFailure.noReply(4, .incomplete).message)
        ),
        (.list, "phone-query-pending", .failure(PhoneReadFailure.noReply(4, .pending).message)),
        (.grid, "phone-before-change", .failure(PhoneReadFailure.beforeChange.message)),
        (.list, "phone-verifying", .failure(PhoneReadFailure.verifyingChange.message)),
      ]
    #endif
    let desktop = PanelLayout.allCases.map { ($0, String(describing: $0), nil as HeadsetRead?) }
    let routes: [(PanelLayout, String, HeadsetRead?)] = [
      (.menu, "menu-connect", nil), (.menu, "menu-select", nil), (.menu, "menu-wait", nil),
      (.menu, "menu-outputs", nil), (.menu, "menu-partial", nil), (.menu, "menu-denied", nil),
    ]
    for (layout, name, mode) in desktop + mobileCases + routes {
      var state = ClipState()
      let active = !name.hasPrefix("menu-")
      var outputs = [
        Output(name: "MacBook Pro 扬声器", bluetooth: false, current: !active, routeID: 2)
      ]
      if name.hasPrefix("phone") { outputs = [] }
      if active || name == "menu-select" || name == "menu-outputs" {
        outputs.append(Output(name: "LinkBuds Clip", bluetooth: true, current: active, routeID: 1))
      }
      state.refresh { outputs }
      state.headset = active ? .result(.voice) : .idle
      let mac = MacOutputControls(
        state: state,
        link: name == "menu-connect" || name == "menu-wait"
          ? .paired : name == "menu-denied" ? .denied : .connected,
        progress: name == "menu-wait" ? "正在连接 Clip…" : nil, error: nil,
        connect: {}, choose: { _ in }, expanded: name == "menu-outputs")
      var details = PhoneInfo()
      details.acceptBattery(Data([87]))
      details.acceptFirmware(Data("2.0.3".utf8))
      let content: AnyView
      if name.hasPrefix("phone") {
        state.selectPreview(.background)
        content = AnyView(
          Panel(
            state: state, layout: layout, refresh: {}, select: { _ in },
            phoneMode: mode.map { ($0, {}) }, phoneStatus: .information(details), readDetails: {}
          ).dynamicTypeSize(name == "phone-large" ? .accessibility1 : .large))
      } else if layout == .menu {
        content = AnyView(
          QuickPanel(
            state: state, refresh: {}, read: {}, select: { _ in }, mac: mac, showWindow: {},
            quit: {}))
      } else {
        content = AnyView(
          Panel(state: state, layout: layout, refresh: {}, select: { _ in }, readMode: {}, mac: mac)
        )
      }
      let filename = name + ".png"
      let width = layout == .menu ? 344 : 390
      let view =
        content
        .frame(width: CGFloat(width))
        .background(Panel.backdrop)
        .environment(\.colorScheme, .light)
      let renderer = ImageRenderer(content: view)
      renderer.scale = 2
      let image = try #require(renderer.cgImage)
      #expect(image.width == width * 2)
      #expect(image.height > 450)
      let data = try #require(
        NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
      try data.write(to: folder.appendingPathComponent(filename))
    }
  }
#endif
