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
      ("phone-ears-large", .result(.standard)),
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
      if name == "phone-live" || name == "phone-ears-large" {
        details.ears = EarLevels([0x23, 9, 100, 0, 100, 0, 10, 10])
      }
      let panel = Panel(
        state: state, refresh: {}, select: { _ in },
        phoneMode: mode.map { ($0, {}) },
        connection: .init(
          handoff: PhoneHandoff(), configured: { _ in true }, connect: { _ in }, configure: { _ in }
        ), phoneStatus: .information(details), readDetails: {}
      ).dynamicTypeSize(name.hasSuffix("-large") ? .accessibility1 : .large)
      try render(panel.frame(width: 390).background(Panel.backdrop), name, width: 390)
    }
  }

  @Test @MainActor func onlyModeGlyphsUseTemplateTint() {
    let modes = Mode.allCases.map(\.glyph) + NoiseMode.allCases.map(\.glyph)
    #expect(modes == [.standard, .background, .voice, .leakage, .cancelling, .ambient, .off])
    #expect(Set(MacGlyph.images.keys) == Set(modes + [.clip, .xm5]))
    for (glyph, image) in MacGlyph.images {
      #expect(image.isValid)
      #expect(image.isTemplate == modes.contains(glyph))
      if modes.contains(glyph) { #expect(glyph.image(for: .dark) === image) }
    }
  }

  @Test @MainActor func headsetFinishesFollowAppearance() throws {
    func meanBrightness(_ image: NSImage) throws -> CGFloat {
      let data = try #require(image.tiffRepresentation)
      let bitmap = try #require(NSBitmapImageRep(data: data))
      var samples: [CGFloat] = []
      for y in stride(from: 0, to: bitmap.pixelsHigh, by: 5) {
        for x in stride(from: 0, to: bitmap.pixelsWide, by: 5) {
          if let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
            color.alphaComponent > 0.9
          {
            samples.append(color.brightnessComponent)
          }
        }
      }
      try #require(!samples.isEmpty)
      return samples.reduce(0, +) / CGFloat(samples.count)
    }

    var whites: [CGFloat] = []
    for glyph in [MacGlyph.clip, .xm5] {
      let graphite = try #require(glyph.image(for: .light))
      let white = try #require(glyph.image(for: .dark))
      #expect(graphite.size == white.size)
      #expect(!white.isTemplate)
      #expect(try meanBrightness(graphite) < 0.4)
      let brightness = try meanBrightness(white)
      #expect(brightness > 0.8)
      whites.append(brightness)
    }
    #expect(abs(whites[0] - whites[1]) < 0.06)
  }

  @Test @MainActor func renderMenus() throws {
    let cases: [(String, ClipLink, HeadsetRead?)] = [
      ("menu-xm5", .paired, nil), ("menu-xm5-error", .paired, nil),
      ("menu-xm5-dark", .paired, nil), ("menu-xm5-options", .paired, nil),
      ("menu-room", .connected, .result(.background)),
      ("menu", .connected, .result(.voice)), ("menu-switching", .connected, .switching(.voice)),
      ("menu-connect", .paired, nil),
      ("menu-select", .connected, nil), ("menu-wait", .paired, nil),
      ("menu-outputs", .missing, nil), ("menu-partial", .connected, nil),
      ("menu-many", .paired, nil), ("menu-fixed", .missing, nil),
      ("menu-denied", .denied, nil), ("menu-read", .connected, .readOnly(.standard)),
      ("menu-error", .connected, .failure("未能确认切换结果，请重新读取。")),
      ("menu-dark", .connected, .result(.background)), ("menu-loading", .connected, .loading),
    ]
    for (name, link, mode) in cases {
      var state = ClipState()
      let xm5 = name.hasPrefix("menu-xm5")
      let fixed = name == "menu-fixed"
      var outputs = [
        Output(
          name: "Mac mini Speakers", bluetooth: false, current: mode == nil && !xm5 && !fixed,
          routeID: 2, kind: .builtIn),
        Output(
          name: "External Headphones", bluetooth: false, current: false, routeID: 3, kind: .wired),
        Output(name: "Display", bluetooth: false, current: fixed, routeID: 4, kind: .display),
      ]
      if mode != nil || name == "menu-select" {
        outputs.append(
          Output(name: "LinkBuds Clip", bluetooth: true, current: mode != nil, routeID: 1))
      }
      if xm5 || name == "menu-select" {
        outputs.append(Output(name: "WH-1000XM5", bluetooth: true, current: xm5, routeID: 7))
      }
      if name == "menu-many" || name == "menu-xm5-options" {
        outputs.append(
          Output(name: "USB", bluetooth: false, current: false, routeID: 8, kind: .usb))
        outputs.append(
          Output(name: "Receiver", bluetooth: false, current: false, routeID: 9, kind: .airPlay))
      }
      state.refresh { outputs }
      state.headset = mode ?? .idle
      let otherLink: ClipLink = link == .missing || link == .denied ? link : .paired
      let dark = name.hasSuffix("-dark")
      let menu = QuickPanel(
        state: state,
        links: [.clip: link, .xm5: xm5 || name == "menu-select" ? .connected : otherLink],
        noise: name == "menu-xm5-error"
          ? .failure("未能确认切换结果，请重新读取。") : xm5 ? .result(.ambient) : .idle,
        volume: fixed ? nil : OutputVolume(level: 0.42, muted: false),
        backgroundRoom: mode?.canChange == true ? .middle : nil,
        progress: name == "menu-wait" ? .connecting(.clip) : nil, error: nil,
        refresh: {}, select: { _ in }, selectRoom: { _ in }, selectNoise: { _ in },
        changeVolume: { _, _ in },
        connect: { _ in }, choose: { _ in }, disconnect: { _ in }, quit: {})
      let background = Color(white: dark ? 0.18 : 0.96)
      let height = try render(menu.background(background), name, width: 244, dark: dark)
      if name == "menu-room" || name == "menu-dark" {
        for room in BackgroundRoom.allCases {
          var gesture = RoomDrag(room)
          gesture.showing = true
          let dragHeight = try render(
            menu.panel(drag: gesture).background(background),
            "\(name)-\(room.rawValue)", width: 244, dark: dark)
          #expect(dragHeight == height)
        }
      }
      if ["menu-outputs", "menu-select", "menu-connect", "menu-wait"].contains(name) {
        #expect(height == 178)
      }
      if ["menu", "menu-xm5", "menu-switching", "menu-loading"].contains(name) {
        #expect(height == 268)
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
    #expect(image.height > (width == 390 ? 450 : 176))
    let data = try #require(
      NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    try data.write(to: folder.appendingPathComponent(filename))
    return image.height
  }
#endif
