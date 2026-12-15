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

  enum HeadsetAction: Equatable {
    case connect
    case choose(Output)
    case disconnect(Output)
    case unavailable(String)

    var enabled: Bool {
      if case .unavailable = self { return false }
      return true
    }

    func title(_ model: Headphone) -> String {
      switch self {
      case .connect: "连接 " + model.rawValue
      case .choose: "切换至 " + model.rawValue
      case .disconnect: "断开 " + model.rawValue
      case .unavailable(let reason): model.rawValue + " · " + reason
      }
    }
  }

  extension ClipState {
    var otherOutputs: [Output] {
      outputs.filter { $0.headphone == nil && ($0.selectable || $0.current) }
        .sorted { $0.kind.rawValue < $1.kind.rawValue }
    }

    func action(for model: Headphone, link: ClipLink) -> HeadsetAction {
      guard detection != .checking, detection != .failed else { return .unavailable("输出未知") }
      let matches = outputs.filter { $0.headphone == model }
      guard matches.count <= 1 else { return .unavailable("检测到多副同型号耳机") }
      if let output = matches.first {
        if canChoose(output) { return .choose(output) }
        if currentHeadphone == model, link == .connected, output.routeID != nil {
          return .disconnect(output)
        }
        return .unavailable(output.current ? "当前输出 · " + link.title : "不可用")
      }
      switch link {
      case .paired, .unchecked: return .connect
      case .connected: return .unavailable("等待音频输出")
      default: return .unavailable(link.title)
      }
    }
  }

  extension Output {
    var symbol: String {
      if kind == .builtIn && name.localizedCaseInsensitiveContains("Mac mini") {
        return "macmini.fill"
      }
      return kind.symbol
    }
    var inactive: Output {
      Output(
        name: name, bluetooth: bluetooth, current: false, routeID: routeID,
        selectable: selectable, kind: kind)
    }
  }
#endif
