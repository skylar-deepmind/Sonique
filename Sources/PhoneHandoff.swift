import Foundation

/// Only the system route can confirm output. A callback carries no authority to connect.
struct PhoneHandoff: Equatable {
  static let name = "Sonique Clip"
  static let scheme = "sonique-clip"
  static let create = URL(string: "shortcuts://create-shortcut")!
  static let edit = URL(string: "shortcuts://open-shortcut?name=Sonique%20Clip")!

  enum Outcome: String, CaseIterable {
    case success, cancel, error
  }

  enum Failure: Equatable {
    case unavailable, cancelled, shortcut, unconfirmed

    var message: String {
      switch self {
      case .unavailable: "无法打开「快捷指令」，请检查是否已安装。"
      case .cancelled: "已取消连接。"
      case .shortcut: "快捷指令未完成，请检查名称和播放位置。"
      case .unconfirmed: "未切到 Clip，请检查快捷指令或在「设置 → 蓝牙」中连接。"
      }
    }
  }

  struct Request: Equatable {
    let id = UUID()
    let deadline: ContinuousClock.Instant

    func callback(_ outcome: Outcome) -> URL {
      URL(string: "\(PhoneHandoff.scheme)://handoff/\(id.uuidString)/\(outcome.rawValue)")!
    }

    var url: URL {
      var components = URLComponents()
      components.scheme = "shortcuts"
      components.host = "x-callback-url"
      components.path = "/run-shortcut"
      components.queryItems =
        [URLQueryItem(name: "name", value: PhoneHandoff.name)]
        + Outcome.allCases.map {
          URLQueryItem(name: "x-" + $0.rawValue, value: callback($0).absoluteString)
        }
      return components.url!
    }
  }

  private(set) var request: Request?
  private(set) var failure: Failure?
  private var returned = false

  mutating func begin(
    enabled: Bool, active: Bool, output: ClipState, busy: Bool,
    now: ContinuousClock.Instant = .now
  ) -> Request? {
    guard enabled, active, !busy, request == nil,
      output.detection == .missing || output.detection == .available
    else { return nil }
    let next = Request(deadline: now.advanced(by: .seconds(15)))
    request = next
    failure = nil
    returned = false
    return next
  }

  mutating func opened(_ id: UUID, accepted: Bool) {
    guard request?.id == id, !accepted, !returned else { return }
    request = nil
    failure = .unavailable
  }

  mutating func handle(_ url: URL, now: ContinuousClock.Instant = .now) -> Bool {
    // Ignore any result/error text supplied by Shortcuts. Match only a single live attempt.
    guard let request, now < request.deadline, !returned,
      var address = URLComponents(url: url, resolvingAgainstBaseURL: false)
    else { return false }
    address.query = nil
    guard let outcome = Outcome.allCases.first(where: { request.callback($0) == address.url })
    else { return false }
    returned = true
    if outcome != .success {
      self.request = nil
      failure = outcome == .cancel ? .cancelled : .shortcut
    }
    return true
  }

  mutating func observe(_ output: ClipState, now: ContinuousClock.Instant = .now) {
    if output.singleClipOutput {
      self = Self()
    } else if let request, now >= request.deadline {
      self.request = nil
      failure = .unconfirmed
    }
  }
}
