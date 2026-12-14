#if os(macOS)
  import CoreBluetooth
  import IOBluetooth

  enum ClipLink: Equatable {
    case unchecked, denied, missing, multiple, paired, connected

    var title: String {
      switch self {
      case .unchecked: "蓝牙状态待检查"
      case .denied: "未获蓝牙访问权限"
      case .missing: "未找到已配对的 Clip"
      case .multiple: "已配对多副 Clip"
      case .paired: "蓝牙已配对，未连接"
      case .connected: "蓝牙已连接"
      }
    }
  }

  @MainActor struct MacRouting {
    var link: () -> ClipLink
    var connect: @MainActor (ClipLink) async throws -> Void
    var select: (UInt32) throws -> Void
    var interval: Duration = .milliseconds(200)

    static let system = MacRouting(
      link: { inspect().0 },
      connect: { expected in
        // Both the initial permission prompt and the baseband request can block.
        try await Task.detached {
          if expected == .unchecked {
            _ = IOBluetoothDevice.pairedDevices()
            // Permission may arrive long after the tap. Require a fresh connection request.
            return
          }
          let (status, device) = inspect()
          guard status == .paired, let device else { return }
          guard device.openConnection() == kIOReturnSuccess || device.isConnected() else {
            throw ClipFailure.disconnected
          }
        }.value
      },
      select: SystemAudio.setDefault)

    nonisolated private static func inspect() -> (ClipLink, IOBluetoothDevice?) {
      switch CBManager.authorization {
      case .notDetermined: return (.unchecked, nil)
      case .allowedAlways: break
      default: return (.denied, nil)
      }
      let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
      let matches = paired.filter {
        Output(name: $0.name ?? "", bluetooth: true, current: false).matchesClip
      }
      guard let device = matches.first else { return (.missing, nil) }
      guard matches.count == 1 else { return (.multiple, nil) }
      return (device.isConnected() ? .connected : .paired, device)
    }
  }
#endif
