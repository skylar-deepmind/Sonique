import Foundation

enum Headphone: String, CaseIterable, Identifiable, Sendable {
  case clip = "LinkBuds Clip"
  case xm5 = "WH-1000XM5"

  var id: Self { self }
  var shortName: String { self == .clip ? "Clip" : "XM5" }
  var symbol: String { self == .clip ? "earbuds" : "headphones" }
}

struct Output: Equatable, Sendable {
  let name: String
  let bluetooth: Bool
  let current: Bool
  var routeID: UInt32? = nil

  var selectable = true
  #if os(macOS)
    var kind: OutputKind = .other
  #endif

  var matchesClip: Bool { headphone == .clip }

  var headphone: Headphone? {
    guard bluetooth else { return nil }
    let normalized = name.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(
      separator: " ")
    switch normalized {
    case "linkbuds clip", "wf-lc900": return .clip
    case "wh-1000xm5": return .xm5
    default: return nil
    }
  }
}

enum Detection: Equatable, Sendable {
  case checking, current, available, missing, failed

  init(outputs: [Output]) {
    let matches = outputs.filter(\.matchesClip)
    self = matches.contains(where: \.current) ? .current : matches.isEmpty ? .missing : .available
  }

}

enum Mode: String, CaseIterable, Sendable {
  case standard = "标准"
  case background = "背景音"
  case voice = "人声增强"
  case leakage = "漏音抑制"
}

typealias HeadsetRead = ModeRead<Mode>

enum ModeRead<Choice: RawRepresentable & Equatable>: Equatable where Choice.RawValue == String {
  case idle, loading, retrying
  case result(Choice)
  case switching(Choice)
  case readOnly(Choice)
  case failure(String)

  var changing: Bool {
    if case .switching = self { return true }
    return false
  }

  var pending: Bool {
    changing || self == .loading || self == .retrying
  }

  var confirmed: Choice? {
    switch self {
    case .result(let mode), .readOnly(let mode): mode
    default: nil
    }
  }

  var canChange: Bool {
    if case .result = self { return true }
    return false
  }

  var title: String {
    switch self {
    case .idle: "读取耳机音效"
    case .loading: "正在读取…"
    case .retrying: "正在重新连接…"
    case .result(let mode), .readOnly(let mode): "上次读取 · " + mode.rawValue
    case .switching(let mode): "正在切换至" + mode.rawValue + "…"
    case .failure: "重新读取"
    }
  }
}

struct ClipState {
  var headset: HeadsetRead = .idle
  private(set) var outputs: [Output] = []
  var currentName: String? {
    let names = outputs.filter(\.current).map(\.name).filter { !$0.isEmpty }
    return names.isEmpty ? nil : names.joined(separator: "、")
  }

  var currentOutput: Output? {
    let current = outputs.filter(\.current)
    return current.count == 1 ? current.first : nil
  }

  var currentHeadphone: Headphone? {
    guard let model = currentOutput?.headphone,
      outputs.filter({ $0.headphone == model }).count == 1
    else { return nil }
    return model
  }

  var singleClipOutput: Bool {
    outputs.count == 1 && detection == .current
  }

  var phoneOutputHint: String? {
    if currentHeadphone != nil { return nil }
    return switch detection {
    case .checking: nil
    case .failed: "无法读取音频输出，请刷新。"
    case .current where singleClipOutput: nil
    case .current: "请只选择 Clip 作为输出。"
    case .available, .missing: "找不到耳机时，请在「设置 → 蓝牙」中连接。"
    }
  }

  func canChoose(_ output: Output) -> Bool {
    guard output.selectable, output.routeID != nil, !output.name.isEmpty,
      outputs.contains(output), !output.current
    else { return false }
    if let model = output.headphone, outputs.filter({ $0.headphone == model }).count != 1 {
      return false
    }
    return outputs.filter { $0.name == output.name && $0.bluetooth == output.bluetooth }.count == 1
  }

  private(set) var routeIDs: Set<UInt32> = []
  private(set) var detection: Detection = .checking

  mutating func refresh(using read: () throws -> [Output]) {
    let previous = detection
    let previousIDs = routeIDs
    do {
      outputs = try read()
      detection = Detection(outputs: outputs)
      routeIDs = Set(outputs.filter(\.matchesClip).compactMap(\.routeID))
    } catch {
      outputs = []
      routeIDs = []
      detection = .failed
    }
    if detection != previous || routeIDs != previousIDs { headset = .idle }
  }
}
