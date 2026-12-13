#if DEBUG
  import Foundation
  import Testing

  @testable import SoniqueKit

  @Test func phoneRequiresOneMatchingModelAndServiceOnTheSameAccessory() throws {
    let ready = PhoneAccessory(model: " YY2999 ", offersMode: true)
    let waiting = PhoneAccessory(model: "YY2999", offersMode: false)
    let other = PhoneAccessory(model: "YY29990", offersMode: true)
    #expect(try PhoneAccessory.select([]) == nil)
    #expect(try PhoneAccessory.select([waiting]) == nil)
    #expect(try PhoneAccessory.select([.init(model: "", offersMode: false), ready]) == 1)
    #expect(throws: ClipFailure.ambiguous) { try PhoneAccessory.select([ready, waiting]) }
    #expect(throws: ClipFailure.ambiguous) { try PhoneAccessory.select([ready, other]) }
    #expect(throws: ClipFailure.unsupported) { try PhoneAccessory.select([waiting, other]) }
    #expect(throws: ClipFailure.unsupported) {
      try PhoneAccessory.select([.init(model: "LinkBuds Clip", offersMode: true)])
    }
  }

  private func reply(_ bytes: [UInt8]) -> ArraySlice<UInt8> {
    MDRFrame(table: 12, sequence: 0, payload: bytes).encoded[...]
  }

  @Test(arguments: Mode.allCases)
  func phoneFlushesPartialWritesBeforePublishingReadback(_ mode: Mode) throws {
    var session = PhoneModeExchange()
    var sent: [UInt8] = []
    let messages: [[UInt8]] = [
      [1, 0, 3, 0, 0, 0], [5, 1, 13] + Array("LinkBuds Clip".utf8),
      [5, 2, 5] + Array("2.0.3".utf8), [7, 0, 4, 0xe6, 0, 0xeb, 0, 0xe8, 0, 0xe9, 0],
      [0xe7, 9, mode == .background ? 0 : 1, 0], [0xe7, 6, mode == .voice ? 0 : 1],
      [0xe7, 7, mode == .leakage ? 0 : 1],
    ]
    for message in messages {
      try session.flush { bytes in
        sent.append(bytes[0])
        return 1
      }
      let frame = reply(message)
      try session.receive(frame.prefix(4))
      try session.receive(frame.dropFirst(4))
      #expect(session.mode == nil)
    }
    try session.flush { _ in 0 }
    #expect(session.mode == nil)
    try session.flush { bytes in
      sent += bytes
      return bytes.count
    }
    #expect(session.mode == mode)
    var decoder = MDRFrame.Decoder()
    let frames = try sent.compactMap { try decoder.append($0) }
    #expect(frames.count == 14)
    #expect(frames.filter { $0.table == 1 && $0.payload.isEmpty }.count == 7)
    let requests: [[UInt8]] = [
      [0, 0], [4, 1], [4, 2], [6, 0], [0xe6, 9], [0xe6, 6], [0xe6, 7],
    ]
    #expect(frames.filter { $0.table == 12 }.map(\.payload) == requests)
  }

  @Test func phoneRejectsUnsentQueriesAndBrokenStreams() throws {
    var session = PhoneModeExchange()
    try session.flush { _ in 0 }
    #expect(throws: ClipFailure.inconsistent) {
      try session.receive(reply([1, 0, 3, 0, 0, 0]))
    }
    #expect(session.mode == nil)
    var broken = PhoneModeExchange()
    #expect(throws: ClipFailure.disconnected) { try broken.flush { _ in -1 } }
    #expect(broken.mode == nil)
  }

  @Test @MainActor func phoneReadIsIndependentOfPreviewAndExpires() async {
    var state = ClipState()
    state.selectPreview(.voice)
    var attempts = 0
    let reader = PhoneModeReader(
      route: { "route" },
      query: { _ in
        attempts += 1
        if attempts == 2 { throw ClipFailure.timeout }
        return .background
      })
    reader.read()
    #expect(reader.status == .idle)
    reader.refresh(active: true)
    reader.read()
    reader.read()
    #expect(reader.status == .loading)
    await reader.waitUntilIdle()
    #expect(attempts == 1)
    #expect(reader.status == .readOnly(.background))
    #expect(!reader.status.canChange)
    #expect(state.preview == .voice)
    reader.read()
    #expect(reader.status.confirmed == nil)
    await reader.waitUntilIdle()
    guard case .failure = reader.status else {
      Issue.record("Missing service should offer another read")
      return
    }
    #expect(reader.status.confirmed == nil)
    #expect(attempts == 2)
    reader.read()
    await reader.waitUntilIdle()
    reader.refresh(active: false)
    #expect(reader.status == .idle)
  }

  @Test @MainActor func phoneDiscardsLateResultsAfterSameNameReplacement() async throws {
    @MainActor final class Route {
      var id = "original"
    }
    let route = Route()
    var suspended: CheckedContinuation<Mode, Never>?
    let reader = PhoneModeReader(
      route: { route.id },
      query: { identity in
        if identity == "original" { return await withCheckedContinuation { suspended = $0 } }
        return .leakage
      })
    reader.refresh(active: true)
    reader.read()
    for _ in 0..<100 where suspended == nil { await Task.yield() }
    let old = try #require(suspended)
    route.id = "replacement"
    reader.refresh(active: true)
    #expect(reader.status == .idle)
    reader.read()
    await reader.waitUntilIdle()
    old.resume(returning: .standard)
    await Task.yield()
    #expect(reader.status == .readOnly(.leakage))
  }
#endif
