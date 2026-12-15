#if os(macOS)
  import SwiftUI

  enum MacGlyph: String, CaseIterable {
    case clip, xm5
    case standard, background, voice, leakage
    case cancelling, ambient, off

    @MainActor static let images: [Self: NSImage] = {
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
        image.isTemplate = glyph != .clip && glyph != .xm5
        images[glyph] = image
      }
      return images
    }()

    @MainActor func icon(_ size: CGFloat) -> some View {
      let image =
        Self.images[self].map(Image.init(nsImage:)) ?? Image(systemName: "questionmark")
      return image.resizable().aspectRatio(contentMode: .fit)
        .frame(width: self == .clip ? 32 : size, height: size)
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
