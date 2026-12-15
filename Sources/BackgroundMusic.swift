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
    let tuning: MusicTuning
    private let start: Start
    private var output: UInt32?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var session: Session?
    private(set) var status = Status.off

    init(tuning: MusicTuning = MusicTuning(), start: Start? = nil) {
      self.tuning = tuning
      self.start =
        start ?? { [control = tuning.control] id in
          try await XM5Audio.start(id, control: control)
        }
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
#endif
