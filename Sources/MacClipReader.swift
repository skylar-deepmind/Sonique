#if os(macOS)
  import CoreBluetooth
  import IOBluetooth

  // Each call owns a fresh stream. No callbacks from a previous device can reach a later read.
  private final class ChannelEvents: NSObject, IOBluetoothRFCOMMChannelDelegate {
    enum Event: Sendable {
      case ready
      case bytes(Data)
      case closed, deadline, settled
    }
    let pipe = AsyncStream<Event>.makeStream(bufferingPolicy: .bufferingOldest(64))

    func rfcommChannelOpenComplete(_ channel: IOBluetoothRFCOMMChannel!, status: IOReturn) {
      pipe.continuation.yield(status == kIOReturnSuccess ? .ready : .closed)
    }

    func rfcommChannelData(
      _ channel: IOBluetoothRFCOMMChannel!, data pointer: UnsafeMutableRawPointer!, length: Int
    ) {
      guard let pointer, length > 0 else { return }
      if case .dropped = pipe.continuation.yield(.bytes(Data(bytes: pointer, count: length))) {
        pipe.continuation.finish()
      }
    }

    func rfcommChannelClosed(_ channel: IOBluetoothRFCOMMChannel!) {
      pipe.continuation.yield(.closed)
    }
  }

  @MainActor enum MacClipReader {
    // Do not reopen a channel while the previous RFCOMM close is still propagating.
    private static var reopenAfter = ContinuousClock.now
    private static var busy = false

    struct Snapshot {
      let reading: ClipReading
      // Swift hashes are process-local. Do not persist or report this binding.
      let binding: Int
    }

    static func read() async throws -> ClipReading {
      try await exchange().reading
    }

    static func exchange(changing target: Mode? = nil, from previous: Snapshot? = nil) async throws
      -> Snapshot
    {
      guard !busy else { throw ClipFailure.disconnected }
      busy = true
      defer { busy = false }
      try await Task.sleep(until: reopenAfter, clock: .continuous)
      try Task.checkCancellation()
      if CBManager.authorization == .notDetermined {
        // The initial OS permission prompt may block the caller until the user responds.
        await Task.detached { _ = IOBluetoothDevice.pairedDevices() }.value
        try Task.checkCancellation()
      }
      guard CBManager.authorization != .denied, CBManager.authorization != .restricted else {
        throw ClipFailure.permission
      }
      let devices = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []
      let candidates = devices.filter {
        $0.isConnected() && Output(name: $0.name ?? "", bluetooth: true, current: false).matchesClip
      }
      if CBManager.authorization == .denied { throw ClipFailure.permission }
      guard let device = candidates.first else { throw ClipFailure.disconnected }
      guard candidates.count == 1 else { throw ClipFailure.ambiguous }
      guard let address = device.addressString, !address.isEmpty else {
        throw ClipFailure.disconnected
      }
      let binding = address.hashValue
      if target != nil, previous?.binding != binding { throw ClipFailure.disconnected }
      var id = UUID(uuidString: "956C7B26-D49A-4BA8-B03F-B17D393CB6E2")!.uuid
      let service = withUnsafeBytes(of: &id) { IOBluetoothSDPUUID(data: Data($0)) }
      var port: BluetoothRFCOMMChannelID = 0
      guard let record = device.getServiceRecord(for: service),
        record.getRFCOMMChannelID(&port) == kIOReturnSuccess, port > 0
      else {
        throw ClipFailure.unsupported
      }
      let events = ChannelEvents()
      var opened: IOBluetoothRFCOMMChannel?
      let status = device.openRFCOMMChannelAsync(&opened, withChannelID: port, delegate: events)
      guard status == kIOReturnSuccess, let channel = opened else { throw ClipFailure.disconnected }
      let deadline = Task {
        try await Task.sleep(for: .seconds(8))
        events.pipe.continuation.yield(.deadline)
      }
      defer {
        deadline.cancel()
        events.pipe.continuation.finish()
        channel.setDelegate(nil)
        channel.close()
        reopenAfter = .now.advanced(by: .milliseconds(850))
      }
      func transmit(_ frame: MDRFrame) throws {
        var bytes = frame.encoded
        let result = bytes.withUnsafeMutableBytes {
          channel.writeSync($0.baseAddress, length: UInt16($0.count))
        }
        guard result == kIOReturnSuccess else { throw ClipFailure.disconnected }
      }

      var decoder = MDRFrame.Decoder()
      var transaction = ClipTransaction(target: target)
      var delay: Task<Void, Error>?
      defer { delay?.cancel() }
      for await event in events.pipe.stream {
        try Task.checkCancellation()
        switch event {
        case .closed: throw ClipFailure.disconnected
        case .deadline: throw transaction.timeout
        case .ready: try transmit(transaction.start)
        case .settled:
          guard transaction.settling else { continue }
          try transmit(transaction.verify())
        case .bytes(let data):
          for byte in data {
            guard let frame = try decoder.append(byte) else { continue }
            for reply in try transaction.receive(frame) {
              try Task.checkCancellation()
              try transmit(reply)
            }
            if transaction.settling && delay == nil {
              // Continue acknowledging asynchronous notifications while the effect settles.
              delay = Task {
                try await Task.sleep(for: .milliseconds(300))
                events.pipe.continuation.yield(.settled)
              }
            }
            if let reading = transaction.reading {
              return Snapshot(reading: reading, binding: binding)
            }
          }
        }
      }
      throw ClipFailure.disconnected
    }
  }
#endif
