#if os(macOS)
  import Foundation
  import Testing
  @testable import SoniqueKit

  private func sample(
    _ mode: Mode, into transaction: inout ClipTransaction, firmware: String = "2.0.3",
    distance: UInt8 = 1
  ) throws -> [[UInt8]] {
    let payloads: [[UInt8]] = [
      [1, 0, 3, 0, 0, 0], [5, 1, 13] + Array("LinkBuds Clip".utf8),
      [5, 2, UInt8(firmware.utf8.count)] + Array(firmware.utf8),
      [7, 0, 4, 0xe6, 0, 0xeb, 0, 0xe8, 0, 0xe9, 0],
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
    let prior = ClipReading(firmware: "2.0.3", mode: .background, distance: before)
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
    let prior = ClipReading(firmware: "2.0.3", mode: .voice, distance: 1)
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

  @Test func switchNeedsReadbackAndPreservesDistance() throws {
    var change = ClipTransaction(target: .background)
    #expect(try sample(.voice, into: &change) == [[0xe8, 6, 1]])
    #expect(try change.receive(ack1).isEmpty)
    #expect(try change.receive(ack0).first?.payload == [0xe8, 9, 0, 1])
    _ = try change.receive(ack1)
    #expect(change.settling)
    #expect(change.reading == nil)
    _ = change.verify()
    #expect(try sample(.background, into: &change).isEmpty)
    #expect(change.reading?.mode == .background)
  }

  @Test func noWriteForUnsupportedOrUnchangedMode() throws {
    var change = ClipTransaction(target: .voice)
    #expect(throws: ClipFailure.unsupported) {
      _ = try sample(.standard, into: &change, firmware: "1.0.0")
    }
    var unchanged = ClipTransaction(target: .voice)
    #expect(try sample(.voice, into: &unchanged).isEmpty)
    #expect(unchanged.reading?.mode == .voice)
  }

  @Test func mismatchNeverConfirmsOrRetries() throws {
    var change = ClipTransaction(target: .standard)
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
    guard baseline.reading.firmware == ClipTransaction.supportedFirmware else {
      throw ClipFailure.unsupported
    }
    var failure: Error?
    do {
      for target in Mode.allCases where target != baseline.reading.mode {
        let actual = try await MacClipReader.exchange(changing: target, from: baseline)
        guard actual.reading.mode == target, actual.reading.distance == baseline.reading.distance
        else {
          throw ClipFailure.inconsistent
        }
        print("Confirmed \(target.rawValue)")
      }
    } catch {
      failure = error
      print("Switch stopped: \(error)")
    }
    let restored = try await MacClipReader.exchange(changing: baseline.reading.mode, from: baseline)
    let independent = try await MacClipReader.exchange()
    try #require(restored.reading == baseline.reading && independent.reading == baseline.reading)
    print("Restoration independently verified")
    if let failure { throw failure }
  }
#endif
