#if os(macOS)
  struct OutputVolume: Equatable {
    let level: Double
    let muted: Bool?
  }

  enum VolumeAction: Equatable {
    case level(Double)
    case mute(Bool)
  }

  struct VolumeControl {
    var read: (UInt32) throws -> OutputVolume = SystemAudio.volume
    var write: (UInt32, VolumeAction) throws -> Void = SystemAudio.setVolume
  }
#elseif os(iOS)
  import MediaPlayer
  import SwiftUI

  struct PhoneVolume: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
      let view = MPVolumeView()
      view.tintColor = .systemIndigo
      return view
    }
    func updateUIView(_ view: MPVolumeView, context: Context) {}
  }
#endif
