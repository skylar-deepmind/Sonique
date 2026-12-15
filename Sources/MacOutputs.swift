#if os(macOS)
  import CoreAudio

  enum OutputKind: Int, Sendable {
    case builtIn, wired, display, usb, wireless, airPlay, other, virtual

    init(transport: UInt32, terminal: UInt32?, name: String) {
      switch transport {
      case kAudioDeviceTransportTypeHDMI, kAudioDeviceTransportTypeDisplayPort: self = .display
      case kAudioDeviceTransportTypeBluetooth, kAudioDeviceTransportTypeBluetoothLE:
        self = .wireless
      case kAudioDeviceTransportTypeAirPlay: self = .airPlay
      case kAudioDeviceTransportTypeVirtual, kAudioDeviceTransportTypeAggregate: self = .virtual
      case kAudioDeviceTransportTypeBuiltIn:
        let headphones =
          terminal == kAudioStreamTerminalTypeHeadphones
          || name.localizedCaseInsensitiveContains("headphone") || name.contains("耳机")
        self = headphones ? .wired : .builtIn
      case kAudioDeviceTransportTypeUSB:
        self = terminal == kAudioStreamTerminalTypeHeadphones ? .wired : .usb
      default: self = .other
      }
    }

    var symbol: String {
      switch self {
      case .builtIn: "speaker.wave.2.fill"
      case .wired: "earpods"
      case .display: "display"
      case .usb: "cable.connector"
      case .wireless: "hifispeaker.fill"
      case .airPlay: "airplayaudio"
      case .other: "speaker.fill"
      case .virtual: "waveform.path"
      }
    }
  }

  enum OutputButton: Equatable, Identifiable {
    case route(Output)
    case headset(Headphone, ClipLink)

    enum ID: Hashable {
      case route(UInt32?)
      case headset(Headphone)
    }

    var id: ID {
      switch self {
      case .route(let output): .route(output.routeID)
      case .headset(let model, _): .headset(model)
      }
    }

    var symbol: String {
      switch self {
      case .route(let output):
        if let model = output.headphone { return model.symbol }
        if output.kind == .builtIn && output.name.localizedCaseInsensitiveContains("Mac mini") {
          return "macmini.fill"
        }
        return output.kind.symbol
      case .headset(let model, _): return model.symbol
      }
    }

    static func items(_ state: ClipState, links: [Headphone: ClipLink]) -> [Self] {
      guard state.detection != .checking, state.detection != .failed else { return [] }
      var items: [Self] = []
      for model in Headphone.allCases {
        let matches = state.outputs.filter { $0.headphone == model }
        if !matches.isEmpty {
          items += matches.map(Self.route)
        } else if let link = links[model], link != .missing && link != .denied {
          items.append(.headset(model, link))
        }
      }
      let others = state.outputs.filter { $0.headphone == nil && ($0.selectable || $0.current) }
        .sorted { $0.kind.rawValue < $1.kind.rawValue }
      return items + others.map(Self.route)
    }
  }
#endif
