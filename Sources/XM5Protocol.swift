#if os(macOS)
  enum NoiseMode: String, CaseIterable {
    case cancelling = "降噪"
    case ambient = "环境声"
    case off = "关闭"
  }

  struct XM5Reading: Equatable {
    let firmware: String
    let mode: NoiseMode
    let ambientSelected: Bool
    let focus: UInt8
    let level: UInt8
    var writable: Bool { firmware == "2.5.1" }
  }

  // WH-1000XM5 uses the dual NC/ASM control. Keep the stored ambient settings intact.
  struct XM5Transaction: MacTransaction {
    private enum Step {
      case version, model, firmware, functions, mode, writing, settling, checking
    }
    private var step = Step.version
    private var sequence: UInt8 = 0
    private var firmware = ""
    private let target: NoiseMode?
    private let expected: XM5Reading?
    private(set) var reading: XM5Reading?

    init(target: NoiseMode? = nil, expected: XM5Reading? = nil) {
      self.target = target
      self.expected = expected
    }

    var start: MDRFrame { MDRFrame(table: 12, sequence: 0, payload: [0, 0]) }
    var settling: Bool { step == .settling }
    var timeout: ClipFailure {
      switch step {
      case .writing, .settling: .writeTimeout
      case .checking: .readbackTimeout
      default: .timeout
      }
    }

    private mutating func next(_ payload: [UInt8]) -> MDRFrame {
      sequence ^= 1
      return MDRFrame(table: 12, sequence: sequence, payload: payload)
    }

    mutating func verify() -> MDRFrame {
      step = .checking
      return next([0x66, 0x17])
    }

    mutating func receive(_ frame: MDRFrame) throws -> [MDRFrame] {
      guard reading == nil else { return [] }
      let p = frame.payload
      if frame.table == 1, p.isEmpty, step == .writing, frame.sequence == sequence ^ 1 {
        step = .settling
      }
      guard [12, 14].contains(frame.table) else { return [] }
      let ack = MDRFrame(table: 1, sequence: frame.sequence ^ 1, payload: [])
      guard frame.table == 12 else { return [ack] }
      switch step {
      case .version where p.starts(with: [1, 0]):
        guard p.count == 8, p[2] == 3 else { throw ClipFailure.unsupported }
        step = .model
        return [ack, next([4, 1])]
      case .model where p.starts(with: [5, 1]):
        guard p == [5, 1, 10] + Array("WH-1000XM5".utf8) else { throw ClipFailure.unsupported }
        step = .firmware
        return [ack, next([4, 2])]
      case .firmware where p.starts(with: [5, 2]):
        guard p.count > 3, p.count <= 18, Int(p[2]) == p.count - 3,
          p.dropFirst(3).allSatisfy({ $0 == 46 || (48...57).contains($0) })
        else { throw ClipFailure.malformed }
        firmware = String(decoding: p.dropFirst(3), as: UTF8.self)
        step = .functions
        return [ack, next([6, 0])]
      case .functions where p.starts(with: [7, 0]):
        guard p.count >= 3, p.count == 3 + 2 * Int(p[2]),
          stride(from: 3, to: p.count, by: 2).contains(where: { p[$0] == 0x6b })
        else { throw ClipFailure.unsupported }
        step = .mode
        return [ack, next([0x66, 0x17])]
      case .mode, .checking:
        guard p.starts(with: [0x67, 0x17]) else { return [ack] }
        guard p.count == 7, p[2] == 1, p[3] <= 1, p[4] <= 1, p[5] <= 1, p[6] <= 20
        else { throw ClipFailure.malformed }
        let mode: NoiseMode = p[3] == 0 ? .off : p[4] == 0 ? .cancelling : .ambient
        let sample = XM5Reading(
          firmware: firmware, mode: mode, ambientSelected: p[4] == 1, focus: p[5], level: p[6])
        guard let target else {
          reading = sample
          return [ack]
        }
        guard let expected, sample.writable else { throw ClipFailure.unsupported }
        if step == .checking {
          guard mode == target, expected.focus == sample.focus, expected.level == sample.level
          else { throw ClipFailure.inconsistent }
          reading = sample
          return [ack]
        }
        guard sample == expected else { throw ClipFailure.inconsistent }
        guard mode != target else {
          reading = sample
          return [ack]
        }
        step = .writing
        let ambient = target == .off ? sample.ambientSelected : target == .ambient
        return [ack, next([0x68, 0x17, 1, target == .off ? 0 : 1, ambient ? 1 : 0, p[5], p[6]])]
      default: return [ack]
      }
    }
  }
#endif
