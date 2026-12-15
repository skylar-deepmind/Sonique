#if os(macOS)
  import AppKit
  import SwiftUI
  import Testing
  @testable import SoniqueKit

  @Test @MainActor func renderLayouts() throws {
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
    for (layout, name, mode) in mobileCases {
      var state = ClipState()
      state.refresh { [Output(name: "LinkBuds Clip", bluetooth: true, current: true, routeID: 1)] }
      state.headset = .result(.voice)
      var details = PhoneInfo()
      details.acceptBattery(Data([87]))
      details.acceptFirmware(Data("2.0.3".utf8))
      state.selectPreview(.background)
      let panel = Panel(
        state: state, layout: layout, refresh: {}, select: { _ in },
        phoneMode: mode.map { ($0, {}) }, phoneStatus: .information(details), readDetails: {}
      ).dynamicTypeSize(name == "phone-large" ? .accessibility1 : .large)
      try render(panel.frame(width: 390).background(Panel.backdrop), name, width: 390)
    }
  }

  @Test @MainActor func renderMenus() throws {
    let cases: [(String, ClipLink, HeadsetRead?)] = [
      ("menu-xm5", .paired, nil), ("menu-xm5-on", .paired, nil), ("menu-xm5-error", .paired, nil),
      ("menu-xm5-dark", .paired, nil), ("menu-xm5-options", .paired, nil),
      ("menu", .connected, .result(.voice)), ("menu-connect", .paired, nil),
      ("menu-select", .connected, nil), ("menu-wait", .paired, nil),
      ("menu-outputs", .connected, nil), ("menu-partial", .connected, nil),
      ("menu-denied", .denied, nil), ("menu-read", .connected, .readOnly(.standard)),
      ("menu-error", .connected, .failure("未能确认切换结果，请重新读取。")),
      ("menu-dark", .connected, .result(.background)), ("menu-loading", .connected, .loading),
    ]
    for (name, link, mode) in cases {
      var state = ClipState()
      var outputs = [
        Output(name: "MacBook Pro 扬声器", bluetooth: false, current: mode == nil, routeID: 2)
      ]
      if mode != nil || name == "menu-select" || name == "menu-outputs" {
        outputs.append(
          Output(name: "LinkBuds Clip", bluetooth: true, current: mode != nil, routeID: 1))
      }
      if name.hasPrefix("menu-xm5") {
        outputs = [Output(name: "WH-1000XM5", bluetooth: true, current: true, routeID: 7)]
      }
      state.refresh { outputs }
      state.headset = mode ?? .idle
      let tuning = MusicTuning(defaults: nil)
      if name == "menu-xm5-dark" { tuning.select(.ceiling) }
      if name == "menu-xm5-options" {
        tuning.select(.cafe)
        tuning.adjust(\.distance, to: 82)
        outputs.append(
          Output(name: "MacBook Pro 扬声器", bluetooth: false, current: false, routeID: 2))
        state.refresh { outputs }
      }
      let dark = name.hasSuffix("-dark")
      let menu = QuickPanel(
        state: state, link: link, progress: name == "menu-wait" ? "正在连接 Clip…" : nil, error: nil,
        refresh: {}, read: {}, select: { _ in }, connect: {}, choose: { _ in }, quit: {},
        music: name == "menu-xm5-on"
          ? .running : name == "menu-xm5-error" ? .failed(XM5Audio.Failure.silent.message) : .off,
        setMusic: { _ in }, tuning: tuning,
        expanded: name == "menu-outputs" || name == "menu-xm5-options",
        adjusting: ["menu-xm5-on", "menu-xm5-dark", "menu-xm5-options"].contains(name))
      try render(
        menu.background(dark ? Color(white: 0.18) : Color(white: 0.96)),
        name, width: 296, dark: dark)
    }
  }

  @MainActor private func render(
    _ content: some View, _ name: String, width: Int, dark: Bool = false
  ) throws {
    let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
      .appendingPathComponent(".build/previews")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let filename = name + ".png"
    let view = content.environment(\.colorScheme, dark ? .dark : .light)
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2
    let image: CGImage
    if name.hasPrefix("menu-xm5") {
      // ImageRenderer omits the AppKit-backed sliders.
      let host = NSHostingView(rootView: view)
      host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
      host.frame.size = host.fittingSize
      host.layoutSubtreeIfNeeded()
      let rep = try #require(
        NSBitmapImageRep(
          bitmapDataPlanes: nil,
          pixelsWide: Int(host.bounds.width * 2), pixelsHigh: Int(host.bounds.height * 2),
          bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
          colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32))
      rep.size = host.bounds.size
      host.cacheDisplay(in: host.bounds, to: rep)
      image = try #require(rep.cgImage)
    } else {
      image = try #require(renderer.cgImage)
    }
    #expect(image.width == width * 2)
    #expect(image.height > (width == 390 ? 450 : 200))
    let data = try #require(
      NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    try data.write(to: folder.appendingPathComponent(filename))
  }
#endif
