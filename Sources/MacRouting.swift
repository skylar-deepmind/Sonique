#if os(macOS)
  import CoreBluetooth
  import IOBluetooth

  enum ClipLink: Equatable {
    case unchecked, denied, missing, multiple, paired, connected

    var title: String {
      switch self {
      case .unchecked: "蓝牙状态待检查"
      case .denied: "未获蓝牙访问权限"
      case .missing: "未配对"
      case .multiple: "已配对多副同型号耳机"
      case .paired: "已配对"
      case .connected: "蓝牙已连接"
      }
    }
  }

  enum RoutingActivity: Equatable {
    case connecting(Headphone)
    case selecting(Headphone?)
    case disconnecting(Headphone)

    var model: Headphone? {
      switch self {
      case .connecting(let model), .disconnecting(let model): model
      case .selecting(let model): model
      }
    }
  }

  // Keep the registration alive on the main run loop. A notification is only a
  // reason to resample, never evidence for selecting or controlling a device.
  final class MacConnectionObserver {
    private final class Listener: NSObject {
      let refresh: @MainActor @Sendable () -> Void

      init(_ refresh: @escaping @MainActor @Sendable () -> Void) {
        self.refresh = refresh
      }

      @objc func connected(_ note: IOBluetoothUserNotification, _ device: IOBluetoothDevice) {
        Task { @MainActor [refresh] in refresh() }
      }
    }

    private let listener: Listener
    private let registration: IOBluetoothUserNotification

    @MainActor init?(_ refresh: @escaping @MainActor @Sendable () -> Void) {
      guard CBManager.authorization == .allowedAlways else { return nil }
      listener = Listener(refresh)
      guard
        let token = IOBluetoothDevice.register(
          forConnectNotifications: listener, selector: #selector(Listener.connected(_:_:)))
      else { return nil }
      registration = token
    }

    deinit { registration.unregister() }
  }

  @MainActor struct MacRouting {
    var link: (Headphone) -> ClipLink
    var connect: @MainActor (Headphone, ClipLink) async throws -> Void
    var select: (UInt32) throws -> Void
    var disconnect: @MainActor (Output) async throws -> Void = { _ in
      throw ClipFailure.unsupported
    }
    var interval: Duration = .milliseconds(200)

    static let system = MacRouting(
      link: { inspect($0).0 },
      connect: { model, expected in
        // Both the initial permission prompt and the baseband request can block.
        try await Task.detached {
          if expected == .unchecked {
            _ = IOBluetoothDevice.pairedDevices()
            // Permission may arrive long after the tap. Require a fresh connection request.
            return
          }
          let (status, device) = inspect(model)
          guard status == .paired, let device else { return }
          guard device.openConnection() == kIOReturnSuccess || device.isConnected() else {
            throw ClipFailure.disconnected
          }
        }.value
      },
      select: SystemAudio.setDefault,
      disconnect: { output in
        try await Task.detached {
          guard let model = output.headphone else { throw ClipFailure.unsupported }
          let (status, device) = inspect(model)
          var live = ClipState()
          live.refresh(using: SystemAudio.read)
          guard status == .connected, let device, live.currentHeadphone == model,
            live.currentOutput == output, device.closeConnection() == kIOReturnSuccess
          else { throw ClipFailure.disconnected }
        }.value
      })

    nonisolated private static func inspect(_ model: Headphone) -> (ClipLink, IOBluetoothDevice?) {
      switch CBManager.authorization {
      case .notDetermined: return (.unchecked, nil)
      case .allowedAlways: break
      default: return (.denied, nil)
      }
      let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
      let matches = paired.filter {
        Output(name: $0.name ?? "", bluetooth: true, current: false).headphone == model
      }
      guard let device = matches.first else { return (.missing, nil) }
      guard matches.count == 1 else { return (.multiple, nil) }
      return (device.isConnected() ? .connected : .paired, device)
    }
  }
#endif
