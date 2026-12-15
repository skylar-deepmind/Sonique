#if os(macOS)
  import SwiftUI

  enum MacGlyph: String, CaseIterable {
    case clip, xm5
    case standard, background, voice, leakage
    case cancelling, ambient, off

    private var resource: URL? {
      #if SWIFT_PACKAGE
        let bundle = Bundle.module
      #else
        let bundle = Bundle.main
      #endif
      return bundle.url(forResource: rawValue, withExtension: "svg", subdirectory: "MacIcons")
    }

    @MainActor static let images: [Self: NSImage] = {
      var images: [Self: NSImage] = [:]
      for glyph in allCases {
        guard let url = glyph.resource, let image = NSImage(contentsOf: url) else { continue }
        image.isTemplate = glyph != .clip && glyph != .xm5
        images[glyph] = image
      }
      return images
    }()

    // Both models use the same graphite stops. Reuse their geometry and lighting in warm white.
    @MainActor private static let whiteHeadsets: [Self: NSImage] = {
      let finish = [
        "#08090b": "#969187", "#17191c": "#c2bdb4", "#27292b": "#d9d4ca",
        "#373a3e": "#e5e1d9", "#51555a": "#f1eee7", "#777c81": "#f9f7f1",
        "#bec3c7": "#fffef9", "#f6fafc": "#ffffff",
      ]
      var images: [Self: NSImage] = [:]
      for glyph in [Self.clip, .xm5] {
        guard let url = glyph.resource, var svg = try? String(contentsOf: url, encoding: .utf8)
        else { continue }
        for (graphite, white) in finish {
          svg = svg.replacingOccurrences(of: graphite, with: white)
        }
        images[glyph] = NSImage(data: Data(svg.utf8))
      }
      return images
    }()

    @MainActor func image(for scheme: ColorScheme) -> NSImage? {
      if scheme == .dark, let white = Self.whiteHeadsets[self] { return white }
      return Self.images[self]
    }

    @MainActor func icon(_ size: CGFloat) -> some View {
      Icon(glyph: self, size: size)
    }

    private struct Icon: View {
      let glyph: MacGlyph
      let size: CGFloat
      @Environment(\.colorScheme) private var scheme

      var body: some View {
        let image =
          glyph.image(for: scheme).map(Image.init(nsImage:)) ?? Image(systemName: "questionmark")
        return image.resizable().aspectRatio(contentMode: .fit)
          .frame(width: glyph == .clip ? 32 : size, height: size)
          .accessibilityHidden(true)
      }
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
