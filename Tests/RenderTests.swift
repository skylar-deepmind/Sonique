#if os(macOS)
  import AppKit
  import SwiftUI
  import Testing
  @testable import SoniqueKit

  @Test @MainActor func renderLayouts() throws {
    let folder = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
      .appendingPathComponent(".build/previews")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for layout in PanelLayout.allCases {
      var state = ClipState()
      state.refresh { [Output(name: "LinkBuds Clip", bluetooth: true, current: true)] }
      state.headset = .result(.standard)
      state.selectPreview(.voice)
      let view = Panel(state: state, layout: layout, refresh: {}, select: { _ in }, readMode: {})
        .frame(width: 390)
        .background(Panel.backdrop)
        .environment(\.colorScheme, .light)
      let renderer = ImageRenderer(content: view)
      renderer.scale = 2
      let image = try #require(renderer.cgImage)
      #expect(image.width == 780)
      #expect(image.height > 450)
      let data = try #require(
        NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
      try data.write(to: folder.appendingPathComponent("\(layout).png"))
    }
  }
#endif
