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
        (.grid, "phone-before-change", .failure(PhoneReadFailure.beforeChange.message)),
        (.list, "phone-verifying", .failure(PhoneReadFailure.verifyingChange.message)),
      ]
    #endif
    let desktop = PanelLayout.allCases.map { ($0, String(describing: $0), nil as HeadsetRead?) }
    for (layout, name, mode) in desktop + mobileCases {
      var state = ClipState()
      state.refresh { [Output(name: "LinkBuds Clip", bluetooth: true, current: true)] }
      state.headset = .result(.voice)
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
            state: state, refresh: {}, read: {}, select: { _ in }, showWindow: {}, quit: {}))
      } else {
        content = AnyView(
          Panel(state: state, layout: layout, refresh: {}, select: { _ in }, readMode: {}))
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
