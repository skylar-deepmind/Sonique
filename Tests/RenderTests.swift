#if os(macOS)
  import AppKit
  import SwiftUI
  import Testing
  @testable import SoniqueKit

  @Test @MainActor func renderLayouts() throws {
    var mobileCases: [(String, HeadsetRead?)] = [
      ("phone", nil), ("phone-xm5", nil), ("phone-idle", nil),
      ("phone-read", .readOnly(.voice)),
      ("phone-live", .result(.background)),
      ("phone-switch", .switching(.leakage)),
      ("phone-unconfirmed", .failure("未能确认切换，耳机音效可能已变化。请重新读取。")),
      ("phone-large", .loading),
      ("phone-retry", .failure("未找到音效服务。若耳机还连着其他设备，可断开那边的连接后重试。")),
    ]
    #if DEBUG
      mobileCases += [
        ("phone-input-early", .failure(PhoneReadFailure.earlyInput.message)),
        ("phone-input-mixed", .failure(PhoneReadFailure.mixedInput.message)),
        ("phone-input-other", .failure(PhoneReadFailure.otherFrames.message)),
        ("phone-query-partial", .failure(PhoneReadFailure.pendingQuery(4).message)),
        ("phone-query-timeout", .failure(PhoneReadFailure.noReply(4).message)),
        ("phone-query-ack", .failure(PhoneReadFailure.noReply(4, .acknowledgement).message)),
        (
          "phone-query-fragment",
          .failure(PhoneReadFailure.noReply(4, .incomplete).message)
        ),
        ("phone-query-pending", .failure(PhoneReadFailure.noReply(4, .pending).message)),
        ("phone-before-change", .failure(PhoneReadFailure.beforeChange.message)),
        ("phone-verifying", .failure(PhoneReadFailure.verifyingChange.message)),
      ]
    #endif
    for (name, mode) in mobileCases {
      var state = ClipState()
      state.refresh { [Output(name: "LinkBuds Clip", bluetooth: true, current: true, routeID: 1)] }
      if name == "phone-xm5" {
        state.refresh { [Output(name: "WH-1000XM5", bluetooth: true, current: true)] }
      } else if name == "phone-idle" {
        state.refresh { [Output(name: "iPhone 扬声器", bluetooth: false, current: true)] }
      }
      var details = PhoneInfo()
      details.acceptBattery(Data([87]))
      details.acceptFirmware(Data("2.0.3".utf8))
      let panel = Panel(
        state: state, refresh: {}, select: { _ in },
        phoneMode: mode.map { ($0, {}) },
        connection: .init(
          handoff: PhoneHandoff(), configured: { _ in true }, connect: { _ in }, configure: { _ in }
        ), phoneStatus: .information(details), readDetails: {}
      ).dynamicTypeSize(name == "phone-large" ? .accessibility1 : .large)
      try render(panel.frame(width: 390).background(Panel.backdrop), name, width: 390)
    }
  }

  @Test @MainActor func renderMenus() throws {
    let cases: [(String, ClipLink, HeadsetRead?)] = [
      ("menu-xm5", .paired, nil), ("menu-xm5-error", .paired, nil),
      ("menu-xm5-dark", .paired, nil), ("menu-xm5-options", .paired, nil),
      ("menu", .connected, .result(.voice)), ("menu-connect", .paired, nil),
      ("menu-select", .connected, nil), ("menu-wait", .paired, nil),
      ("menu-outputs", .connected, nil), ("menu-partial", .connected, nil),
      ("menu-denied", .denied, nil), ("menu-read", .connected, .readOnly(.standard)),
      ("menu-error", .connected, .failure("未能确认切换结果，请重新读取。")),
      ("menu-dark", .connected, .result(.background)), ("menu-loading", .connected, .loading),
    ]
    var collapsedHeight: Int?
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
      let xm5 = name.hasPrefix("menu-xm5")
      if name == "menu-xm5-options" {
        outputs.append(
          Output(name: "MacBook Pro 扬声器", bluetooth: false, current: false, routeID: 2))
        state.refresh { outputs }
      }
      let dark = name.hasSuffix("-dark")
      let menu = QuickPanel(
        state: state, links: [.clip: link, .xm5: xm5 ? .connected : .paired],
        noise: name == "menu-xm5-error"
          ? .failure("未能确认切换结果，请重新读取。") : xm5 ? .result(.ambient) : .idle,
        volume: OutputVolume(level: 0.42, muted: false),
        progress: name == "menu-wait" ? "正在连接 Clip…" : nil, error: nil,
        refresh: {}, read: {}, select: { _ in }, selectNoise: { _ in }, changeVolume: { _, _ in },
        connect: { _ in }, choose: { _ in }, quit: {},
        expanded: name == "menu-outputs" || name == "menu-xm5-options")
      let height = try render(
        menu.background(dark ? Color(white: 0.18) : Color(white: 0.96)),
        name, width: 296, dark: dark)
      if name == "menu-select" { collapsedHeight = height }
      if name == "menu-outputs" {
        // Two output rows replace one shortcut. Keeping the duplicate adds another full row.
        let collapsed = try #require(collapsedHeight)
        #expect((40...100).contains(height - collapsed))
      }
    }
  }

  @discardableResult @MainActor private func render(
    _ content: some View, _ name: String, width: Int, dark: Bool = false
  ) throws -> Int {
    let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
      .appendingPathComponent(".build/previews")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let filename = name + ".png"
    let view = content.environment(\.colorScheme, dark ? .dark : .light)
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2
    let image: CGImage
    if name.hasPrefix("menu") {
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
    return image.height
  }
#endif
