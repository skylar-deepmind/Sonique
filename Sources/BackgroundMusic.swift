#if os(macOS)
  import Foundation
  import Observation

  extension ClipState {
    var xm5Output: UInt32? {
      let matches = outputs.filter {
        $0.bluetooth
          && $0.name.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "WH-1000XM5"
      }
      guard matches.count == 1, matches[0].current, outputs.filter(\.current).count == 1 else {
        return nil
      }
      return matches[0].routeID
    }
  }

  @MainActor @Observable final class BackgroundMusic {
    enum Status: Equatable {
      case off, starting, running
      case failed(String)
    }

    struct Session: Sendable {
      var healthy: @Sendable () -> Bool
      var stop: @Sendable () -> Void
    }

    typealias Start = @Sendable (UInt32) async throws -> Session
    private let start: Start
    private var output: UInt32?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var session: Session?
    private(set) var status = Status.off

    init(start: @escaping Start = XM5Audio.start) {
      self.start = start
    }

    func update(output: UInt32?) {
      guard self.output != output else { return }
      stop()
      self.output = output
    }

    func stop() {
      task?.cancel()
      task = nil
      session?.stop()
      session = nil
      status = .off
    }

    func enable() {
      guard let output, task == nil, session == nil else { return }
      status = .starting
      task = Task { [weak self, start] in
        do {
          let result = try await start(output)
          guard !Task.isCancelled, self?.output == output else {
            result.stop()
            return
          }
          self?.session = result
          self?.status = .running
          while !Task.isCancelled {
            try await Task.sleep(for: .seconds(1))
            guard result.healthy() else { throw XM5Audio.Failure.interrupted }
          }
        } catch {
          guard !Task.isCancelled else { return }
          self?.session?.stop()
          self?.session = nil
          self?.status = .failed((error as? XM5Audio.Failure ?? .unavailable).message)
          self?.task = nil
        }
      }
    }
  }

  // The audio callback exclusively owns this state. Allocate the delay lines before starting I/O.
  struct RoomEffect {
    private var left: [Float]
    private var right: [Float]
    private var index = 0
    private let near: Int
    private let far: Int
    private let damping: Float
    private var lowL: Float = 0
    private var lowR: Float = 0

    init(rate: Double) {
      near = Int(rate * 0.013)
      far = Int(rate * 0.023)
      let length = Int(rate * 0.041)
      left = .init(repeating: 0, count: length)
      right = .init(repeating: 0, count: length)
      damping = Float(1 - exp(-2 * Double.pi * 4500 / rate))
    }

    // A quieter, narrower direct signal, two asymmetric reflections and a decaying diffuse tail.
    mutating func process(_ l: Float, _ r: Float) -> (Float, Float) {
      let l = l.isFinite ? max(-1, min(1, l)) : 0
      let r = r.isFinite ? max(-1, min(1, r)) : 0
      lowL += damping * (l - lowL)
      lowR += damping * (r - lowR)
      let a = index >= near ? index - near : index + left.count - near
      let b = index >= far ? index - far : index + left.count - far
      let echoL = 0.15 * left[a] + 0.10 * right[b] + 0.06 * right[index]
      let echoR = 0.15 * right[b] + 0.10 * left[a] + 0.06 * left[index]
      let feedbackL = 0.18 * (right[index] + left[b])
      let feedbackR = 0.18 * (left[index] - right[a])
      left[index] = lowL + feedbackL
      right[index] = lowR + feedbackR
      index += 1
      if index == left.count { index = 0 }
      return (0.31 * lowL + 0.10 * lowR + echoL, 0.31 * lowR + 0.10 * lowL + echoR)
    }
  }
#endif
