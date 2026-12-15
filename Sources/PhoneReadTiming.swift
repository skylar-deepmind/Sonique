#if DEBUG
  import Foundation

  // Record only first occurrences, relative to this read. No identifiers or stream contents.
  @MainActor final class PhoneReadTiming {
    typealias Instant = ContinuousClock.Instant

    enum Event: String {
      case accessory, opening, input, output, writable, sent, received, reused
      case pending, budget, retry, versionRetry, resumed, verified
    }

    private let start: Instant
    private let deadline: Instant
    private var lastCheck: Instant?
    private var seen: Set<Event> = []
    private var fields: [String] = []

    init(start: Instant, deadline: Instant) {
      self.start = start
      self.deadline = deadline
    }

    func checkedRecovery(at time: Instant) {
      lastCheck = time
    }

    func record(_ event: Event, at time: Instant = .now) {
      guard seen.insert(event).inserted else { return }
      fields.append("\(event.rawValue)=\(milliseconds(start.duration(to: time)))")
      if event == .sent || event == .budget || event == .retry {
        fields.append("left=\(milliseconds(time.duration(to: deadline)))")
      }
      if event == .budget || event == .retry, let lastCheck {
        fields.append("check=\(milliseconds(start.duration(to: lastCheck)))")
      }
      if event == .retry {
        fields.append("second")
        seen.removeAll()
      }
    }

    func submitted(_ index: Int, at time: Instant = .now) {
      fields.append("q\(index)=\(milliseconds(start.duration(to: time)))")
      fields.append("left\(index)=\(milliseconds(time.duration(to: deadline)))")
    }

    func timedOut(_ index: Int, input: PhoneReplyInput) {
      fields.append("input\(index)=\(input.rawValue)")
    }

    func validated(_ index: Int, at time: Instant = .now) {
      fields.append("r\(index)=\(milliseconds(start.duration(to: time)))")
    }

    func report(at end: Instant = .now) -> String {
      "Sonique read ms: " + fields.joined(separator: " ")
        + " end=\(milliseconds(start.duration(to: end)))"
    }

    private func milliseconds(_ duration: Duration) -> Int64 {
      let parts = duration.components
      return parts.seconds * 1000 + parts.attoseconds / 1_000_000_000_000_000
    }
  }
#endif
