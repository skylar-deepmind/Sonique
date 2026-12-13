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

  @Test func phoneAcceptsReplyOnceQueryIsSentEvenWithTrailingAckQueued() throws {
    var session = PhoneModeExchange()
    try session.flush { $0.count }
    try session.receive(reply([1, 0, 3, 0, 0, 0]))
    let notification = MDRFrame(table: 14, sequence: 1, payload: [0])
    try session.receive(notification.encoded[...])
    let ackSize = MDRFrame(table: 1, sequence: 0, payload: []).encoded.count
    try session.flush { max(0, $0.count - ackSize) }
    try session.receive(reply([5, 1, 13] + Array("LinkBuds Clip".utf8)))
    #expect(session.mode == nil)
  }

  @Test func phoneRejectsReplyToPartiallySentQuery() throws {
    var session = PhoneModeExchange()
    try session.flush { $0.count - 1 }
    #expect(throws: ClipFailure.inconsistent) {
      try session.receive(reply([1, 0, 3, 0, 0, 0]))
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
    #expect(try streams.checkedResult(at: .now.advanced(by: .seconds(3))) == nil)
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
    #expect(try streams.checkedResult(at: .now.advanced(by: .seconds(3))) == nil)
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
      .silence, .silentAfterRetry, .acknowledged, .incomplete, .otherFrames, .noReply(3),
      .invalidReply(5), .changed,
    ] {
      let reader = PhoneModeReader(route: { "clip" }, query: { _ in throw reason })
      reader.refresh(active: true)
      reader.read()
      await reader.waitUntilIdle()
      #expect(reader.status == .failure(reason.message))
      #expect(reader.status.confirmed == nil)
    }
  }

  @Test func phoneRepeatsOnlyTheFirstSilentQueryOnce() throws {
    var exchange = PhoneModeExchange()
    var sent: [[UInt8]] = []
    let before = ContinuousClock.now
    let send: ([UInt8]) -> Int = { bytes in
      sent.append(bytes)
      return bytes.count
    }
    try exchange.retrySilentQuery(at: before, send: send)
    try exchange.flush(send)
    try exchange.retrySilentQuery(at: before.advanced(by: .milliseconds(1999)), send: send)
    #expect(sent == [ClipQuery().request.encoded])
    let after = ContinuousClock.now.advanced(by: .seconds(2))
    for _ in 0..<10 { try exchange.retrySilentQuery(at: after, send: send) }
    #expect(sent == Array(repeating: ClipQuery().request.encoded, count: 2))
    #expect(exchange.timeout == .silentAfterRetry)
    #expect(exchange.mode == nil)
    try exchange.receive(reply([1, 0, 3, 0, 0, 0]))
    try exchange.flush(send)
    #expect(exchange.replies == 1)
    #expect(exchange.mode == nil)
    try exchange.retrySilentQuery(at: after.advanced(by: .seconds(4)), send: send)
    #expect(sent.count == 3)
  }

  @Test func phoneNeverRetriesAfterInputOrAnIncompleteSend() throws {
    let inputs: [[UInt8]] = [
      [0x3e], MDRFrame(table: 1, sequence: 1, payload: []).encoded,
      MDRFrame(table: 14, sequence: 0, payload: [1]).encoded, Array(reply([1, 0, 3, 0, 0, 0])),
    ]
    for input in inputs {
      var exchange = PhoneModeExchange()
      try exchange.flush { $0.count }
      try exchange.receive(input[...])
      try exchange.flush { $0.count }
      try exchange.retrySilentQuery(at: .now.advanced(by: .seconds(3))) { bytes in
        Issue.record("Retried after receiving data")
        return bytes.count
      }
    }
    var partial = PhoneModeExchange()
    try partial.flush { $0.count - 1 }
    try partial.retrySilentQuery(at: .now.advanced(by: .seconds(3))) { bytes in
      Issue.record("Retried an incomplete initial request")
      return bytes.count
    }
    #expect(partial.timeout == .notSent)
  }

  @Test @MainActor func phoneRetryChecksBindingAndStreamLifetime() throws {
    let input = InputStream(data: Data())
    let output = OutputStream.toMemory()
    var valid = true
    let streams = PhoneModeStreams(
      input: input, output: output,
      validate: { if !valid { throw PhoneReadFailure.lostAccessory } }, wake: {})
    streams.open()
    streams.stream(input, handle: .openCompleted)
    streams.stream(output, handle: .openCompleted)
    streams.stream(output, handle: .hasSpaceAvailable)
    let after = ContinuousClock.now.advanced(by: .seconds(3))
    valid = false
    #expect(throws: PhoneReadFailure.lostAccessory) { try streams.checkedResult(at: after) }
    #expect(streams.timeout == .silence)
    valid = true
    #expect(try streams.checkedResult(at: after) == nil)
    #expect(streams.timeout == .silentAfterRetry)
    streams.close()
    #expect(try streams.checkedResult(at: after) == nil)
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
    #expect(exchange.timeout == .otherFrames)
    #expect(exchange.replies == 0)
    #expect(exchange.mode == nil)
    try exchange.receive(reply([1, 0, 3, 0, 0, 0]))
    #expect(exchange.timeout == .noReply(1))
  }

  @Test @MainActor func phoneLaunchReadIsOptInAndCannotReplayOnForeground() async {
    for enabled in [false, true] {
      var attempts = 0
      let reader = PhoneModeReader(
        readOnLaunch: enabled, route: { "clip" },
        query: { _ in
          attempts += 1
          return .voice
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
      query: { _ in
        Issue.record("Unexpected deferred query")
        return .background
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
