#if os(macOS)
  import Foundation
  import Testing
  @testable import SoniqueKit

  private func reply(_ bytes: [UInt8]) -> MDRFrame {
    MDRFrame(table: 12, sequence: 0, payload: bytes)
  }

  private func query(
    _ target: NoiseMode? = nil, previous: XM5Reading? = nil, firmware: String = "2.5.1",
    functions: [UInt8] = [7, 0, 1, 0x6b, 0]
  ) throws -> XM5Transaction {
    var transaction = XM5Transaction(target: target, expected: previous)
    for bytes in [
      [1, 0, 3, 0, 0, 0, 0, 0], [5, 1, 10] + Array("WH-1000XM5".utf8),
      [5, 2, 5] + Array(firmware.utf8), functions,
    ] {
      let commands = try transaction.receive(reply(bytes))
      #expect(commands.first?.table == 1 && commands.last?.payload.first != 0x68)
    }
    return transaction
  }

  private let baseline = XM5Reading(
    firmware: "2.5.1", mode: .ambient, ambientSelected: true, focus: 1, level: 11)
  private let ambient = reply([0x67, 0x17, 1, 1, 1, 1, 11])

  @Test(arguments: NoiseMode.allCases)
  func noiseChangePreservesSettingsAndWaitsForReadback(_ target: NoiseMode) throws {
    var initial = try query()
    _ = try initial.receive(ambient)
    #expect(initial.reading == baseline)
    var previous = baseline
    var start = ambient
    if target == .ambient {
      previous = .init(
        firmware: "2.5.1", mode: .cancelling, ambientSelected: false, focus: 1, level: 11)
      start = reply([0x67, 0x17, 1, 1, 0, 1, 11])
    }
    var change = try query(target, previous: previous)
    let commands = try change.receive(start)
    let write = try #require(commands.last)
    let flags: [UInt8] = [1, target == .off ? 0 : 1, target == .cancelling ? 0 : 1, 1, 11]
    #expect(write.payload == [0x68, 0x17] + flags)
    _ = try change.receive(reply([0x69, 0x17] + flags))
    _ = try change.receive(MDRFrame(table: 1, sequence: write.sequence, payload: []))
    #expect(!change.settling && change.reading == nil)
    _ = try change.receive(MDRFrame(table: 1, sequence: write.sequence ^ 1, payload: []))
    #expect(change.settling && change.reading == nil)
    #expect(change.verify().payload == [0x66, 0x17])
    var stale = change
    #expect(throws: ClipFailure.inconsistent) { _ = try stale.receive(start) }
    _ = try change.receive(reply([0x67, 0x17] + flags))
    #expect(change.reading?.mode == target)
  }

  @Test func noiseRejectsUnverifiedState() throws {
    #expect(throws: ClipFailure.unsupported) { _ = try query(functions: [7, 0, 1, 0, 0x6b]) }
    var wrong = XM5Transaction()
    _ = try wrong.receive(reply([1, 0, 3, 0, 0, 0, 0, 0]))
    #expect(throws: ClipFailure.unsupported) {
      _ = try wrong.receive(reply([5, 1, 10] + Array("WF-1000XM5".utf8)))
    }
    var old = try query(.off, previous: baseline, firmware: "2.5.0")
    #expect(throws: ClipFailure.unsupported) { _ = try old.receive(ambient) }
    var changed = try query(.off, previous: baseline)
    #expect(throws: ClipFailure.inconsistent) {
      _ = try changed.receive(reply([0x67, 0x17, 1, 1, 1, 0, 11]))
    }
    var unstable = try query()
    #expect(throws: ClipFailure.malformed) {
      _ = try unstable.receive(reply([0x67, 0x17, 0, 1, 1, 1, 11]))
    }
    var duplicate = try query(.ambient, previous: baseline)
    let responses = try duplicate.receive(ambient)
    #expect(responses.count == 1 && responses[0].table == 1)
  }

  @Test(.enabled(if: ProcessInfo.processInfo.environment["SONIQUE_XM5_READ"] == "1"))
  @MainActor func readCurrentXM5() async throws {
    let outputs = try SystemAudio.read()
    try #require(outputs.filter { $0.headphone == .xm5 }.count == 1)
    try #require(outputs.first(where: \.current)?.headphone == .xm5)
    let snapshot = try await MacClipReader.noise(nil, nil)
    print("Verified WH-1000XM5 mode", snapshot.reading.mode.rawValue)
    #expect(snapshot.reading.writable)
  }
#endif
