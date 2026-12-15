#if os(macOS)
  import SwiftUI

  enum MacGlyph: String, CaseIterable {
    case clip, xm5
    case standard, background, voice, leakage
    case cancelling, ambient, off

    @MainActor static let templates: [Self: NSImage] = {
      #if SWIFT_PACKAGE
        let bundle = Bundle.module
      #else
        let bundle = Bundle.main
      #endif
      var images: [Self: NSImage] = [:]
      for glyph in allCases {
        guard
          let url = bundle.url(
            forResource: glyph.rawValue, withExtension: "svg", subdirectory: "MacIcons"),
          let image = NSImage(contentsOf: url)
        else { continue }
        image.isTemplate = true
        images[glyph] = image
      }
      return images
    }()

    @MainActor func icon(_ size: CGFloat) -> some View {
      let image =
        Self.templates[self].map(Image.init(nsImage:)) ?? Image(systemName: "questionmark")
      return image.renderingMode(.template).resizable().frame(width: size, height: size)
        .accessibilityHidden(true)
    }
  }

  extension Mode {
    var glyph: MacGlyph {
      switch self {
      case .standard: .standard
      case .background: .background
      case .voice: .voice
      case .leakage: .leakage
      }
    }
  }

  extension NoiseMode {
    var glyph: MacGlyph {
      switch self {
      case .cancelling: .cancelling
      case .ambient: .ambient
      case .off: .off
      }
    }
  }
#endif
