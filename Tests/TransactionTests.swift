#if os(macOS)
  import Foundation
  import Testing
  @testable import SoniqueKit

  private func sample(
    _ mode: Mode, into transaction: inout ClipTransaction, firmware: String = "2.0.3",
    distance: UInt8 = 1, writable: Bool = true
  ) throws -> [[UInt8]] {
    let payloads: [[UInt8]] = [
      [1, 0, 3, 0, 0, 0], [5, 1, 13] + Array("LinkBuds Clip".utf8),
      [5, 2, UInt8(firmware.utf8.count)] + Array(firmware.utf8),
      writable
        ? [7, 0, 4, 0xe6, 0, 0xeb, 0, 0xe8, 0, 0xe9, 0]
        : [7, 0, 3, 0xe6, 0, 0xeb, 0, 0xe9, 0],
      [0xe7, 9, mode == .background ? 0 : 1, distance],
      [0xe7, 6, mode == .voice ? 0 : 1],
      [0xe7, 7, mode == .leakage ? 0 : 1],
    ]
    var writes: [[UInt8]] = []
    for payload in payloads {
      let frames = try transaction.receive(MDRFrame(table: 12, sequence: 0, payload: payload))
      writes += frames.filter { $0.payload.first == 0xe8 }.map(\.payload)
    }
    return writes
  }

  private let ack0 = MDRFrame(table: 1, sequence: 0, payload: [])
  private let ack1 = MDRFrame(table: 1, sequence: 1, payload: [])

  @Test(arguments: BackgroundRoom.allCases)
  func roomChangeWhileActiveUsesOneWriteAndChecksDistance(_ room: BackgroundRoom) throws {
    let before = (room.rawValue + 1) % 3
    let prior = ClipReading(firmware: "2.0.3", mode: .background, distance: before, writable: true)
    var change = ClipTransaction(target: .background, expected: prior, room: room)
    #expect(
      try sample(.background, into: &change, distance: before) == [[0xe8, 9, 0, room.rawValue]])
    _ = try change.receive(ack0)
    #expect(change.settling && change.reading == nil)
    _ = change.verify()
    #expect(try sample(.background, into: &change, distance: room.rawValue).isEmpty)
    #expect(change.reading?.distance == room.rawValue)
    var unchanged = ClipTransaction(target: .background, expected: change.reading, room: room)
    #expect(try sample(.background, into: &unchanged, distance: room.rawValue).isEmpty)
    #expect(unchanged.reading == change.reading)
  }

  @Test func requestedRoomRejectsStaleBaselineOrWrongReadback() throws {
    let prior = ClipReading(firmware: "2.0.3", mode: .voice, distance: 1, writable: true)
    var stale = ClipTransaction(target: .background, expected: prior, room: .large)
    #expect(throws: ClipFailure.inconsistent) { _ = try sample(.voice, into: &stale, distance: 0) }
    var invalid = ClipTransaction(target: .leakage, expected: prior, room: .small)
    #expect(throws: ClipFailure.inconsistent) { _ = try sample(.voice, into: &invalid) }
    var change = ClipTransaction(target: .background, expected: prior, room: .small)
    #expect(try sample(.voice, into: &change) == [[0xe8, 6, 1]])
    #expect(try change.receive(ack0).first?.payload == [0xe8, 9, 0, 0])
    _ = try change.receive(ack1)
    _ = change.verify()
    #expect(throws: ClipFailure.inconsistent) { _ = try sample(.background, into: &change) }
    #expect(change.reading == nil)
  }

  @Test(arguments: ["2.0.3", "2.0.4", "10.1.12", "1.0.0"])
  func switchNeedsReadbackAndPreservesDistance(_ firmware: String) throws {
    var initial = ClipTransaction()
    #expect(try sample(.voice, into: &initial, firmware: firmware).isEmpty)
    var change = ClipTransaction(target: .background, expected: initial.reading)
    #expect(try sample(.voice, into: &change, firmware: firmware) == [[0xe8, 6, 1]])
    #expect(try change.receive(ack1).isEmpty)
    #expect(try change.receive(ack0).first?.payload == [0xe8, 9, 0, 1])
    _ = try change.receive(ack1)
    #expect(change.settling)
    #expect(change.reading == nil)
    _ = change.verify()
    #expect(try sample(.background, into: &change, firmware: firmware).isEmpty)
    #expect(change.reading?.mode == .background)
  }

  @Test func clipRequiresWriteCapabilityOnEveryRead() throws {
    var initial = ClipTransaction()
    #expect(try sample(.standard, into: &initial, writable: false).isEmpty)
    #expect(initial.reading?.status == .readOnly(.standard))
    var blocked = ClipTransaction(target: .voice, expected: initial.reading)
    #expect(throws: ClipFailure.unsupported) { _ = try sample(.standard, into: &blocked) }

    var supported = ClipTransaction()
    _ = try sample(.standard, into: &supported)
    var change = ClipTransaction(target: .voice, expected: supported.reading)
    var missing = change
    #expect(throws: ClipFailure.unsupported) {
      _ = try sample(.standard, into: &missing, writable: false)
    }
    #expect(try sample(.standard, into: &change) == [[0xe8, 6, 0]])
    _ = try change.receive(ack0)
    _ = change.verify()
    #expect(throws: ClipFailure.unsupported) {
      _ = try sample(.voice, into: &change, writable: false)
    }
    #expect(change.reading == nil)
  }

  @Test func clipRejectsStaleOrMissingBaselineAndFirmwareDrift() throws {
    var missing = ClipTransaction(target: .voice)
    #expect(throws: ClipFailure.unsupported) { _ = try sample(.standard, into: &missing) }
    var initial = ClipTransaction()
    _ = try sample(.standard, into: &initial)
    var change = ClipTransaction(target: .voice, expected: initial.reading)
    var stale = change
    #expect(throws: ClipFailure.inconsistent) { _ = try sample(.leakage, into: &stale) }
    var updated = change
    #expect(throws: ClipFailure.inconsistent) {
      _ = try sample(.standard, into: &updated, firmware: "2.0.4")
    }
    _ = try sample(.standard, into: &change)
    _ = try change.receive(ack0)
    _ = change.verify()
    #expect(throws: ClipFailure.inconsistent) {
      _ = try sample(.voice, into: &change, firmware: "2.0.4")
    }
    #expect(change.reading == nil)
    var unchanged = ClipTransaction(target: .standard, expected: initial.reading)
    #expect(try sample(.standard, into: &unchanged).isEmpty)
    #expect(unchanged.reading == initial.reading)
  }

  @Test func mismatchNeverConfirmsOrRetries() throws {
    var initial = ClipTransaction()
    _ = try sample(.leakage, into: &initial)
    var change = ClipTransaction(target: .standard, expected: initial.reading)
    #expect(try sample(.leakage, into: &change) == [[0xe8, 7, 1]])
    _ = try change.receive(ack0)
    _ = change.verify()
    #expect(throws: ClipFailure.inconsistent) { _ = try sample(.leakage, into: &change) }
    #expect(change.reading == nil)
  }

  // Opt in for one controlled physical test only. Normal checks do not touch mode settings.
  @Test(
    .enabled(if: ProcessInfo.processInfo.environment["SONIQUE_LIVE_SWITCH"] == "restore-after-test")
  )
  @MainActor func switchModesAndRestore() async throws {
    let baseline = try await MacClipReader.exchange()
    guard baseline.reading.writable else { throw ClipFailure.unsupported }
    var current = baseline
    var failure: Error?
    do {
      for target in Mode.allCases where target != baseline.reading.mode {
        current = try await MacClipReader.exchange(changing: target, from: current)
        guard current.reading.mode == target, current.reading.distance == baseline.reading.distance
        else {
          throw ClipFailure.inconsistent
        }
        print("Confirmed \(target.rawValue)")
      }
    } catch {
      failure = error
      print("Switch stopped: \(error)")
    }
    let fresh = try await MacClipReader.exchange()
    try #require(
      fresh.binding == baseline.binding && fresh.reading.firmware == baseline.reading.firmware)
    let restored = try await MacClipReader.exchange(changing: baseline.reading.mode, from: fresh)
    let independent = try await MacClipReader.exchange()
    try #require(restored.reading == baseline.reading && independent.reading == baseline.reading)
    print("Restoration independently verified")
    if let failure { throw failure }
  }
#endif
