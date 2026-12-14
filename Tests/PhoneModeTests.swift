#if DEBUG
  import Foundation
  import Testing

  @testable import SoniqueKit

  private func unsupportedSnapshot(mode: Mode, reopened: Bool) -> PhoneModeSnapshot {
    PhoneModeSnapshot(
      reading: ClipReading(firmware: "1.0.0", mode: mode, distance: 1), connectionID: 1,
      reopened: reopened)
  }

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

  @Test func phoneAcceptsReplyOnceQueryIsSentEvenWithTrailingAckQueued() throws {
    var session = PhoneModeExchange()
    try session.flush { $0.count }
    try session.receive(reply([1, 0, 3, 0, 0, 0]))
    let notification = MDRFrame(table: 14, sequence: 1, payload: [0])
    try session.receive(notification.encoded[...])
    let ack = MDRFrame(table: 1, sequence: 0, payload: []).encoded
    // Hold only the notification ACK, regardless of how many writes precede it.
    var capacity = session.queuedBytes - ack.count
    try session.flush {
      let count = min(capacity, $0.count)
      capacity -= count
      return count
    }
    #expect(session.queuedBytes == ack.count)
    #expect(!session.queryPending)
    try session.receive(reply([5, 1, 13] + Array("LinkBuds Clip".utf8)))
    #expect(session.replies == 2)
    #expect(session.mode == nil)
  }

  @Test func phoneRejectsReplyToPartiallySentQuery() throws {
    var session = PhoneModeExchange()
    try session.flush { $0.count - 1 }
    #expect(throws: ClipFailure.inconsistent) {
      try session.receive(reply([1, 0, 3, 0, 0, 0]))
    }
  }

  @Test func phoneCannotValidateAReplyThatStartedBeforeSubmission() throws {
    let version = reply([1, 0, 3, 0, 0, 0])
    for split in 1..<version.count {
      var exchange = PhoneModeExchange()
      try exchange.flush { $0.count - 1 }
      try exchange.receive(version.prefix(split))
      try exchange.flush { $0.count }
      #expect(throws: ClipFailure.malformed) {
        try exchange.receive(version.dropFirst(split))
      }
      #expect(exchange.replies == 0 && !exchange.queryPending)
    }
  }

  @Test func phoneIdentifiesWhenUnrelatedInputArrivedDuringStartup() throws {
    let notice = MDRFrame(table: 14, sequence: 1, payload: [1]).encoded
    let ack = MDRFrame(table: 1, sequence: 1, payload: []).encoded
    var before = PhoneModeExchange()
    try before.receive(notice[...])
    try before.flush { $0.count }
    var after = PhoneModeExchange()
    try after.flush { $0.count }
    try after.receive(notice[...])
    #expect(before.timeout == .earlyInput)
    #expect(after.timeout == .otherFrames)
    try after.receive(ack[...])
    #expect(after.timeout == .mixedInput)
    try after.receive([0x3e])
    #expect(after.timeout == .incomplete)
  }

  @Test func phoneAllowsFreshFrameAfterPartialStartupInput() throws {
    let notice = MDRFrame(table: 14, sequence: 1, payload: [1]).encoded
    for finishNotice in [false, true] {
      var session = PhoneModeExchange()
      try session.receive(notice.prefix(3))
      try session.flush { $0.count }
      if finishNotice { try session.receive(notice.dropFirst(3)) }
      try session.receive(reply([1, 0, 3, 0, 0, 0]))
      #expect(session.replies == 1 && session.queryPending)
      #expect(session.mode == nil)
    }
  }

  @Test(arguments: [true, false])
  @MainActor func phoneWaitsForBothDirectionsBeforeFirstQuery(inputFirst: Bool) throws {
    let input = InputStream(data: Data())
    let output = OutputStream.toMemory()
    let streams = PhoneModeStreams(input: input, output: output, validate: {}, wake: {})
    streams.open()
    defer { streams.close() }
    let first: Stream = inputFirst ? input : output
    let second: Stream = inputFirst ? output : input
    let sent = { output.property(forKey: .dataWrittenToMemoryStreamKey) as? Data }
    streams.stream(first, handle: .openCompleted)
    streams.stream(first, handle: .openCompleted)
    streams.stream(output, handle: .hasSpaceAvailable)
    #expect(streams.timeout == (inputFirst ? .openingOutput : .openingInput))
    #expect(sent() == Data())
    #expect(!streams.silent(at: .now.advanced(by: .seconds(3))))
    #expect(sent() == Data())
    streams.stream(second, handle: .openCompleted)
    streams.stream(output, handle: .hasSpaceAvailable)
    #expect(sent() == Data(ClipQuery().request.encoded))
    #expect(streams.timeout == .silence)
  }

  @Test @MainActor func phoneReadsOnlyOnInputEventsAndIgnoresClosedStreams() throws {
    let input = InputStream(data: Data(reply([1, 0, 3, 0, 0, 0])))
    let output = OutputStream.toMemory()
    var completions = 0
    let streams = PhoneModeStreams(
      input: input, output: output, validate: {}, wake: { completions += 1 })
    streams.open()
    #expect(streams.timeout == .opening)
    streams.stream(output, handle: .openCompleted)
    streams.stream(input, handle: .openCompleted)
    streams.stream(output, handle: .hasSpaceAvailable)
    #expect(streams.timeout == .silence)
    #expect(input.hasBytesAvailable)
    #expect(streams.deadlineFailure == .pendingInput)
    streams.stream(input, handle: .hasBytesAvailable)
    #expect(streams.timeout == .noReply(1))
    #expect(try streams.checkedResult() == nil)
    streams.close()
    streams.stream(input, handle: .endEncountered)
    #expect(completions == 0)
  }

  @Test @MainActor func phoneDoesNotSendAfterClosingDuringSetup() throws {
    let input = InputStream(data: Data())
    let output = OutputStream.toMemory()
    let streams = PhoneModeStreams(input: input, output: output, validate: {}, wake: {})
    streams.open()
    streams.stream(output, handle: [.openCompleted, .hasSpaceAvailable])
    #expect(streams.deadlineFailure == .openingInput)
    streams.close()
    streams.stream(input, handle: .openCompleted)
    #expect(!streams.silent(at: .now.advanced(by: .seconds(3))))
    #expect(streams.deadlineFailure == .openingInput)
  }

  @Test(arguments: [true, false])
  func phoneNotificationCannotAdvanceQuerySequence(beforeVersion: Bool) throws {
    var session = PhoneModeExchange()
    var bytes: [UInt8] = []
    let send: ([UInt8]) -> Int = { packet in
      bytes += packet
      return packet.count
    }
    let notice = MDRFrame(table: 12, sequence: 1, payload: [0xa9, 0, 0]).encoded[...]
    let version = reply([1, 0, 3, 0, 0, 0])
    try session.flush(send)
    for input in beforeVersion ? [notice, version] : [version, notice] {
      try session.receive(input)
      try session.flush(send)
    }
    var decoder = MDRFrame.Decoder()
    let frames = try bytes.compactMap { try decoder.append($0) }
    let requests = frames.filter { $0.table == 12 }
    #expect(requests.map(\.sequence) == [0, 1])
    #expect(requests.map(\.payload) == [[0, 0], [4, 1]])
    #expect(frames.filter { $0.table == 1 }.count == 2)
    #expect(session.replies == 1)
    #expect(session.mode == nil)
  }

  @Test @MainActor func phoneReportsStreamFailureOnce() throws {
    let input = InputStream(data: Data())
    let output = OutputStream.toMemory()
    var completions = 0
    let streams = PhoneModeStreams(
      input: input, output: output, validate: {}, wake: { completions += 1 })
    streams.open()
    defer { streams.close() }
    streams.stream(output, handle: .errorOccurred)
    streams.stream(input, handle: .endEncountered)
    #expect(completions == 1)
    #expect(throws: PhoneReadFailure.stream) { try streams.checkedResult() }
  }

  @Test @MainActor func phoneRevalidatesBeforeSending() throws {
    let input = InputStream(data: Data())
    let output = OutputStream.toMemory()
    let streams = PhoneModeStreams(
      input: input, output: output, validate: { throw PhoneReadFailure.lostAccessory }, wake: {})
    streams.open()
    defer { streams.close() }
    streams.stream(output, handle: .hasSpaceAvailable)
    #expect(streams.timeout == .opening)
    #expect(throws: PhoneReadFailure.lostAccessory) { try streams.checkedResult() }
  }

  @Test @MainActor func phoneShowsFailureStageWithoutSelectingAMode() async {
    for reason in [
      PhoneReadFailure.identity, .session, .lostAccessory, .stream, .notSent, .finalAck,
      .opening, .openingInput, .openingOutput, .pendingInput,
      .silence, .silentAfterReopen, .reopenFailed, .acknowledged, .incomplete, .otherFrames,
      .earlyInput, .mixedInput, .pendingQuery(4), .noReply(3),
      .invalidReply(5), .changed,
    ] {
      let reader = PhoneModeReader(route: { "clip" }, query: { _, _ in throw reason })
      reader.refresh(active: true)
      reader.read()
      await reader.waitUntilIdle()
      #expect(reader.status == .failure(reason.message))
      #expect(reader.status.confirmed == nil)
    }
  }

  @Test func phoneDistinguishesSilencePartialInputAcksAndUnrelatedMessages() throws {
    var exchange = PhoneModeExchange()
    try exchange.flush { $0.count }
    #expect(exchange.timeout == .silence)
    let ack = MDRFrame(table: 1, sequence: 1, payload: []).encoded
    try exchange.receive(ack.prefix(2))
    #expect(exchange.timeout == .incomplete)
    try exchange.receive(ack.dropFirst(2))
    #expect(exchange.timeout == .acknowledged)
    try exchange.receive(MDRFrame(table: 14, sequence: 0, payload: [1]).encoded[...])
    #expect(exchange.timeout == .mixedInput)
    #expect(exchange.replies == 0)
    #expect(exchange.mode == nil)
    try exchange.receive(reply([1, 0, 3, 0, 0, 0]))
    #expect(exchange.timeout == .pendingQuery(1))
    try exchange.flush { $0.count }
    #expect(exchange.timeout == .noReply(1))
  }

  @Test @MainActor func phoneLaunchReadIsOptInAndCannotReplayOnForeground() async {
    for enabled in [false, true] {
      var attempts = 0
      let reader = PhoneModeReader(
        readOnLaunch: enabled, route: { "clip" },
        query: { _, _ in
          attempts += 1
          return unsupportedSnapshot(mode: .voice, reopened: false)
        })
      for _ in 0..<3 {
        reader.refresh(active: true)
        reader.readOnFirstActivation()
        await reader.waitUntilIdle()
        reader.refresh(active: false)
      }
      #expect(attempts == (enabled ? 1 : 0))
      reader.refresh(active: true)
      reader.read()
      await reader.waitUntilIdle()
      #expect(reader.status == .readOnly(.voice))
    }
  }

  @Test @MainActor func phoneLaunchWithoutRouteDoesNotReadALaterDevice() async {
    let reader = PhoneModeReader(
      readOnLaunch: true, route: { "clip" },
      query: { _, _ in
        Issue.record("Unexpected deferred query")
        return unsupportedSnapshot(mode: .background, reopened: false)
      })
    reader.readOnFirstActivation()
    reader.refresh(active: true)
    reader.readOnFirstActivation()
    await reader.waitUntilIdle()
    #expect(reader.status == .idle)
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
    #expect(session.timeout == .finalAck)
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
      query: { _, _ in
        attempts += 1
        if attempts == 2 { throw ClipFailure.timeout }
        return unsupportedSnapshot(mode: .background, reopened: true)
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
    var suspended: CheckedContinuation<PhoneModeSnapshot, Never>?
    let reader = PhoneModeReader(
      route: { route.id },
      query: { identity, _ in
        if identity == "original" { return await withCheckedContinuation { suspended = $0 } }
        return unsupportedSnapshot(mode: .leakage, reopened: false)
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
    old.resume(returning: unsupportedSnapshot(mode: .standard, reopened: true))
    await Task.yield()
    #expect(reader.status == .readOnly(.leakage))
  }
#endif
