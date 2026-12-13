import Foundation

extension HeadsetRead {
  var phoneTitle: String {
    switch self {
    case .result(let mode), .readOnly(let mode): "上次读取的音效 · " + mode.rawValue
    case .switching: title
    case .loading: "正在读取音效…"
    case .failure: "重新读取音效"
    default: "读取耳机音效"
    }
  }
}

struct PhoneInfo: Equatable {
  var battery: UInt8?
  var firmware: String?

  var label: String? {
    let parts = [battery.map { "电量 \($0)%" }, firmware.map { "固件 " + $0 }].compactMap { $0 }
    return parts.isEmpty ? nil : parts.joined(separator: "  ·  ")
  }

  mutating func acceptBattery(_ bytes: Data) {
    guard bytes.count == 1, let percent = bytes.first, percent <= 100 else { return }
    battery = percent
  }

  mutating func acceptFirmware(_ bytes: Data) {
    guard bytes.count <= 24, let value = String(data: bytes, encoding: .ascii) else { return }
    let version = value.trimmingCharacters(in: .controlCharacters)
    guard version.range(of: #"^[0-9]{1,3}(\.[0-9]{1,3}){1,3}$"#, options: .regularExpression) != nil
    else { return }
    firmware = version
  }

  static func namedClip(_ name: String?) -> Bool {
    guard let name else { return false }
    let raw = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let stripped = raw.hasPrefix("le_") || raw.hasPrefix("le-") ? String(raw.dropFirst(3)) : raw
    return Output(name: stripped, bluetooth: true, current: true).matchesClip
  }
}

enum PhoneStatus: Equatable {
  case idle, reading
  case information(PhoneInfo)
  case unavailable(String)

  var title: String {
    switch self {
    case .idle: "读取电量和固件"
    case .reading: "正在读取耳机信息…"
    case .information(let info): info.label ?? "重新读取"
    case .unavailable: "重新读取"
    }
  }
}
