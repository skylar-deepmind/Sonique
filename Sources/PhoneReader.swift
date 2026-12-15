#if os(iOS)
  import CoreBluetooth
  import Observation

  @MainActor @Observable final class PhoneReader {
    private(set) var status: PhoneStatus = .idle
    private var session: DetailSession?
    private var hasRoute = false

    func update(current: Bool, force: Bool = false) {
      let changed = current != hasRoute
      hasRoute = current
      guard current else {
        session?.stop()
        session = nil
        status = .idle
        return
      }
      guard session == nil, force || (changed && CBManager.authorization == .allowedAlways) else {
        return
      }
      status = .reading
      let read = DetailSession()
      session = read
      read.start { [weak self, weak read] result in
        guard let self, let read, self.session === read else { return }
        self.session = nil
        self.status = result
        #if DEBUG
          if case .information(let data) = result {
            print(
              "Sonique read completed. Battery available \(data.battery != nil), firmware available \(data.firmware != nil)"
            )
          } else {
            print("Sonique information unavailable")
          }
        #endif
      }
    }
  }

  // One delegate per transaction keeps cancelled or delayed callbacks out of the next request.
  @MainActor
  private final class DetailSession: NSObject, @preconcurrency CBCentralManagerDelegate,
    @preconcurrency CBPeripheralDelegate
  {
    private let batteryService = CBUUID(string: "180F")
    private let deviceService = CBUUID(string: "180A")
    private let level = CBUUID(string: "2A19")
    private let revision = CBUUID(string: "2A26")
    private var manager: CBCentralManager?
    private var peripheral: CBPeripheral?
    private var candidate: CBPeripheral?
    private var deadline: Task<Void, Never>?
    private var selection: Task<Void, Never>?
    private var completion: ((PhoneStatus) -> Void)?
    private var info = PhoneInfo()
    // Service and characteristic UUIDs may be repeated for separate batteries.
    private var pending = Set<ObjectIdentifier>()
    private var retried = Set<ObjectIdentifier>()
    private var retries: [Task<Void, Never>] = []
    private var started = false

    func start(_ completion: @escaping (PhoneStatus) -> Void) {
      self.completion = completion
      manager = CBCentralManager(
        delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
    }

    func stop() {
      completion = nil
      deadline?.cancel()
      for retry in retries { retry.cancel() }
      retries.removeAll()
      selection?.cancel()
      peripheral?.delegate = nil
      manager?.delegate = nil
      manager?.stopScan()
      if let peripheral { manager?.cancelPeripheralConnection(peripheral) }
      manager = nil
      peripheral = nil
      candidate = nil
    }

    private func finish(_ reason: String = "暂时读不到耳机信息，请稍后重试。") {
      guard let done = completion else { return }
      stop()
      done(info.label == nil ? .unavailable(reason) : .information(info))
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
      guard completion != nil else { return }
      switch central.state {
      case .poweredOn:
        guard !started else { return }
        started = true
        deadline = Task { [weak self] in
          do { try await Task.sleep(for: .seconds(12)) } catch { return }
          self?.finish()
        }
        let matches = central.retrieveConnectedPeripherals(withServices: [
          batteryService, deviceService,
        ]).filter { PhoneInfo.namedClip($0.name) }
        guard matches.count <= 1 else {
          finish("发现多副 Clip，请只连接一副。")
          return
        }
        if let match = matches.first {
          connect(match)
        } else {
          // Not all advertising peripherals include these services in their advertisements.
          central.scanForPeripherals(withServices: nil)
        }
      case .poweredOff: finish("请先打开蓝牙。")
      case .unauthorized: finish("请在「设置 → 隐私与安全性 → 蓝牙」允许 Sonique 访问。")
      case .unsupported: finish("此设备不支持蓝牙读取。")
      case .resetting: finish()
      default: break
      }
    }

    func centralManager(
      _ central: CBCentralManager, didDiscover device: CBPeripheral,
      advertisementData data: [String: Any], rssi: NSNumber
    ) {
      guard completion != nil, peripheral == nil,
        PhoneInfo.namedClip(device.name)
          || PhoneInfo.namedClip(data[CBAdvertisementDataLocalNameKey] as? String)
      else { return }
      if let candidate {
        if candidate.identifier != device.identifier { finish("附近有多副 Clip，无法确认设备。") }
        return
      }
      candidate = device
      selection = Task { [weak self] in
        do { try await Task.sleep(for: .milliseconds(650)) } catch { return }
        guard let self, let candidate = self.candidate else { return }
        self.connect(candidate)
      }
    }

    private func connect(_ device: CBPeripheral) {
      manager?.stopScan()
      peripheral = device
      device.delegate = self
      manager?.connect(device)
    }

    func centralManager(_ central: CBCentralManager, didConnect device: CBPeripheral) {
      guard device === peripheral else { return }
      device.discoverServices([batteryService, deviceService])
    }

    func centralManager(
      _ central: CBCentralManager, didFailToConnect device: CBPeripheral, error: Error?
    ) { finish() }
    func centralManager(
      _ central: CBCentralManager, didDisconnectPeripheral device: CBPeripheral, error: Error?
    ) { finish() }

    func peripheral(_ device: CBPeripheral, didDiscoverServices error: Error?) {
      guard device === peripheral, error == nil, let services = device.services else {
        finish()
        return
      }
      for service in services where [batteryService, deviceService].contains(service.uuid) {
        let field = service.uuid == batteryService ? level : revision
        pending.insert(ObjectIdentifier(service))
        device.discoverCharacteristics([field], for: service)
      }
      if pending.isEmpty { finish() }
    }

    func peripheral(
      _ device: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?
    ) {
      guard device === peripheral else { return }
      guard pending.remove(ObjectIdentifier(service)) != nil else { return }
      let expected = service.uuid == batteryService ? level : revision
      if error == nil {
        for field in service.characteristics ?? []
        where field.uuid == expected && field.properties.contains(.read) {
          pending.insert(ObjectIdentifier(field))
          device.readValue(for: field)
        }
      }
      if pending.isEmpty { finish() }
    }

    func peripheral(
      _ device: CBPeripheral, didUpdateValueFor field: CBCharacteristic, error: Error?
    ) {
      let key = ObjectIdentifier(field)
      guard device === peripheral, pending.contains(key) else { return }
      if error == nil, let bytes = field.value {
        if field.uuid == level {
          #if DEBUG
            let kind = bytes.count != 1 ? "malformed" : bytes.first == 0 ? "zero" : "nonzero"
            print("Sonique battery: \(kind) retry=\(retried.contains(key))")
          #endif
          if bytes == Data([0]), retried.insert(key).inserted {
            retries.append(
              Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(800)) } catch { return }
                guard let self, self.peripheral === device, self.pending.contains(key) else {
                  return
                }
                device.readValue(for: field)
              })
            return
          }
          info.acceptBattery(bytes)
        }
        if field.uuid == revision { info.acceptFirmware(bytes) }
      }
      pending.remove(key)
      if pending.isEmpty { finish() }
    }
  }
#endif
