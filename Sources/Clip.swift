import Foundation

struct Output: Sendable {
  let name: String
  let bluetooth: Bool
  let current: Bool

  var matchesClip: Bool {
    guard bluetooth else { return false }
    let normalized = name.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(
      separator: " ")
    return ["linkbuds clip", "wf-lc900"].contains(normalized)
  }
}

enum Detection: Equatable, Sendable {
  case checking, current, available, missing, failed

  init(outputs: [Output]) {
    let matches = outputs.filter(\.matchesClip)
    self = matches.contains(where: \.current) ? .current : matches.isEmpty ? .missing : .available
  }

  var title: String {
    switch self {
    case .checking: "正在检查音频输出"
    case .current: "当前音频输出"
    case .available: "可用，未选为当前输出"
    case .missing:
      #if os(macOS)
        "未在音频输出中找到"
      #else
        "未在当前输出中找到 Clip"
      #endif
    case .failed: "无法读取音频输出"
    }
  }

  var hint: String? {
    switch self {
    case .missing, .available:
      #if os(macOS)
        "在「系统设置 → 声音」中选择 LinkBuds Clip。"
      #else
        "在控制中心的音频输出中选择 LinkBuds Clip。"
      #endif
    case .failed: "请检查系统声音设置，再刷新。"
    default: nil
    }
  }
}

enum Mode: String, CaseIterable, Sendable {
  case standard = "标准"
  case background = "背景音"
  case voice = "人声增强"
  case leakage = "漏音抑制"
}

struct ClipState {
  private(set) var detection: Detection = .checking
  private(set) var preview: Mode?

  mutating func refresh(using read: () throws -> [Output]) {
    do {
      detection = Detection(outputs: try read())
    } catch {
      detection = .failed
    }
  }

  mutating func selectPreview(_ mode: Mode) {
    preview = mode
  }
}
