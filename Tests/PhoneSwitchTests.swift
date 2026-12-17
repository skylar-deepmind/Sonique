#if DEBUG
  import Foundation
  import Testing
  @testable import SoniqueKit

  private func snapshot(_ mode: Mode, firmware: String = "2.0.3", distance: UInt8 = 2, id: Int = 5)
    -> PhoneModeSnapshot
  {
    PhoneModeSnapshot(
      reading: ClipReading(firmware: firmware, mode: mode, distance: distance, writable: true),
      connectionID: id, reopened: false)
  }

  private func sample(_ value: PhoneModeSnapshot) -> [MDRFrame] {
    let firmware = Array(value.reading.firmware.utf8)
    let mode = value.reading.mode
    let payloads: [[UInt8]] = [
      [1, 0, 3, 0, 0, 0], [5, 1, 13] + Array("LinkBuds Clip".utf8),
      [5, 2, UInt8(firmware.count)] + firmware, [7, 0, 4, 0xe6, 0, 0xeb, 0, 0xe8, 0, 0xe9, 0],
      [0xe7, 9, mode == .background ? 0 : 1, value.reading.distance],
      [0xe7, 6, mode == .voice ? 0 : 1], [0xe7, 7, mode == .leakage ? 0 : 1],
    ]
    return payloads.enumerated().map {
      MDRFrame(table: 12, sequence: UInt8($0.offset % 2), payload: $0.element)
    }
  }

  private func drain(_ exchange: inout PhoneModeExchange) throws -> [MDRFrame] {
    var decoder = MDRFrame.Decoder()
    var bytes: [UInt8] = []
    try exchange.flush {
      bytes.append($0[0])
      return 1
    }
    return try bytes.compactMap { try decoder.append($0) }.filter { $0.table == 12 }
  }

  private func receive(_ value: PhoneModeSnapshot, into session: inout PhoneModeExchange) throws {
    for frame in sample(value) {
      let request = try #require(try drain(&session).first)
      #expect(request.payload.first != 0xe8)
      try session.receive(frame.encoded.prefix(3))
      try session.receive(frame.encoded.dropFirst(3))
    }
  }

  private func acknowledge(_ command: MDRFrame, in session: inout PhoneModeExchange) throws {
    let ack = MDRFrame(table: 1, sequence: command.sequence ^ 1, payload: [])
    try session.receive(ack.encoded[...])
  }

  private func withEarSupport(_ snapshot: PhoneModeSnapshot) -> [MDRFrame] {
    var frames = sample(snapshot)
    frames[3] = MDRFrame(
      table: 12, sequence: 1,
      payload: [7, 0, 5, 0xe6, 0, 0xeb, 0, 0xe8, 0, 0xe9, 0, 0x29, 0])
    return frames
  }

  @Test @MainActor func phoneEarLevelsRequireVerifiedReadAndAdvanceSequence() throws {
    var session = PhoneModeExchange()
    let baseline = snapshot(.standard, firmware: "3.1.0")
    for frame in withEarSupport(baseline) {
      #expect(session.requestLevels() == false)
      _ = try drain(&session)
      try session.receive(frame.encoded[...])
    }
    #expect(session.requestLevels() == false)
    _ = try drain(&session)
    #expect(session.requestLevels() == true)
    let levels = MDRFrame(table: 12, sequence: 0, payload: [0x23, 9, 74, 0, 83, 0, 10, 10])
    try session.receive(levels.encoded[...])
    #expect(session.ears == nil)
    #expect(try drain(&session) == [MDRFrame(table: 12, sequence: 1, payload: [0x22, 9])])
    try session.receive(levels.encoded[...])
    #expect(session.reading == nil)
    _ = try drain(&session)
    #expect(session.reading == baseline.reading)
    #expect(session.ears?.label == "左 74% · 右 83%")
    #expect(session.requestLevels() == false)
    try session.continueSession(change: nil)
    #expect(try drain(&session) == [ClipQuery().request])
    #expect(session.ears == nil)
  }

  @Test @MainActor func phoneEarLevelsDoNotDelayUnsupportedOrChangingSessions() throws {
    let baseline = snapshot(.standard)
    var unsupported = PhoneModeExchange()
    try receive(baseline, into: &unsupported)
    _ = try drain(&unsupported)
    #expect(unsupported.requestLevels() == false)
    var changing = PhoneModeExchange(change: PhoneModeChange(previous: baseline, target: .standard))
    for frame in withEarSupport(baseline) {
      _ = try drain(&changing)
      try changing.receive(frame.encoded[...])
    }
    _ = try drain(&changing)
    #expect(changing.requestLevels() == false)
    #expect(changing.reading == baseline.reading)
  }

  @Test @MainActor func phoneOptionalBatteryTimeoutPreservesModeAndClosesStream() throws {
    let session = try SessionFixture()
    session.streams.open()
    defer { session.streams.close() }
    session.ready()
    let baseline = snapshot(.voice)
    for frame in withEarSupport(baseline) { try session.deliver(frame.encoded) }
    let now = ContinuousClock.now
    #expect(try session.streams.checkedResult(at: now) == nil)
    #expect(
      try session.streams.checkedResult(at: now.advanced(by: .seconds(1))) == baseline.reading)
    #expect(!session.streams.canRetain && session.streams.ears == nil)
  }

  @Test @MainActor func phoneReadOffersOneFramePerWriteWithoutChangingTheWireBytes() throws {
    let baseline = snapshot(.background)
    var session = PhoneModeExchange()
    var expected = ClipTransaction()
    var offered: [[UInt8]] = []
    var frames = [expected.start.encoded]
    let send: ([UInt8]) -> Int = {
      offered.append($0)
      return $0.count
    }
    try session.flush(send)
    for frame in sample(baseline) {
      frames += try expected.receive(frame).map(\.encoded)
      try session.receive(frame.encoded[...])
      try session.flush(send)
    }
    #expect(offered == frames)
    #expect(session.reading == baseline.reading)

    let change = PhoneModeChange(previous: baseline, target: .voice)
    var changing = PhoneModeExchange(change: change)
    offered.removeAll()
    try changing.flush(send)
    try changing.receive(sample(baseline)[0].encoded[...])
    try changing.flush(send)
    #expect(offered == [frames[0], frames[1] + frames[2]])
  }

  @Test @MainActor func phoneFifthQueryNeedsACompleteMatchingReplyBeforeDeadline() throws {
    let replies = sample(snapshot(.background))
    let ack = MDRFrame(table: 1, sequence: 1, payload: []).encoded
    let fragment = Array(replies[4].encoded.dropLast())
    let inputs: [([UInt8], PhoneReplyInput)] = [
      ([], .silent), (ack, .acknowledgement), (replies[3].encoded, .other),
      (fragment, .incomplete), (replies[4].encoded, .pending),
      (MDRFrame(table: 1, sequence: 0, payload: []).encoded, .other),
      (ack + fragment, .incomplete), (ack + replies[3].encoded, .other),
    ]
    var messages = Set<String>()
    for (input, expected) in inputs {
      let start = ContinuousClock.now
      let deadline = start.advanced(by: .seconds(10))
      let timing = PhoneReadTiming(start: start, deadline: deadline)
      let attempt = PhoneModeAttempt(deadline: deadline, timing: timing)
      defer { attempt.close() }
      let session = try SessionFixture()
      _ = try attempt.poll(at: start, connectionID: 5) { session.streams }
      session.ready()
      for reply in replies.prefix(4) { try session.deliver(reply.encoded) }
      if !input.isEmpty { try session.deliver(input, signal: expected != .pending) }
      func tick(_ seconds: Int) throws -> ClipReading? {
        try attempt.poll(at: start.advanced(by: .seconds(seconds)), connectionID: 5) {
          throw PhoneReadFailure.session
        }
      }
      #expect(try tick(4) == nil)
      #expect(try tick(6) == nil)
      messages.insert(session.streams.deadlineFailure.message)
      #expect(throws: PhoneReadFailure.noReply(4, expected)) { try tick(10) }
      let report = timing.report(at: deadline)
      #expect(report.contains("left5=") && report.contains("input5=\(expected.rawValue)"))
      #expect(!report.contains("r5=") && !report.contains("q6="))
      var decoder = MDRFrame.Decoder()
      let frames = try #require(session.sent).compactMap { try decoder.append($0) }
      let requests = frames.filter { $0.table == 12 }
      #expect(requests.count == 5)
      #expect(requests.last?.payload == [0xe6, 9])
      #expect(!attempt.reopened)
    }
    #expect(messages.count == 5)
  }

  @Test func phoneReadSeparatesPendingOutputFromNewInputAcrossQueries() throws {
    var session = PhoneModeExchange()
    let replies = sample(snapshot(.voice))
    try session.flush { $0.count }
    for reply in replies.prefix(3) {
      try session.receive(reply.encoded[...])
      try session.flush { $0.count }
    }
    let ack = MDRFrame(table: 1, sequence: 1, payload: []).encoded
    try session.receive((replies[3].encoded + ack)[...])
    try session.flush(deadline: .now.advanced(by: .seconds(-1))) { _ in
      Issue.record("Write after the read deadline")
      return 0
    }
    #expect(session.timeout == .pendingQuery(4))
    var calls = 0
    try session.flush { bytes in
      calls += 1
      return calls == 1 ? bytes.count : 0
    }
    #expect(session.timeout == .pendingQuery(4))
    try session.receive(ack[...])
    try session.flush { $0.count }
    #expect(session.timeout == .noReply(4, .silent))
    try session.receive((ack + replies[4].encoded)[...])
    try session.flush { $0.count }
    #expect(session.timeout == .noReply(5, .silent))
    try session.receive(MDRFrame(table: 1, sequence: 0, payload: []).encoded[...])
    #expect(session.timeout == .noReply(5, .acknowledgement))
  }

  @Test(arguments: [false, true])
  @MainActor func phonePartialFifthQueryResumesOnlyForReadOnlySessions(changing: Bool) throws {
    let baseline = snapshot(.standard)
    let change = changing ? PhoneModeChange(previous: baseline, target: .voice) : nil
    var sink: InputStream?
    var source: OutputStream?
    // Four complete GETs and their acknowledgements leave room for part of GET five.
    Stream.getBoundStreams(withBufferSize: 84, inputStream: &sink, outputStream: &source)
    let capture = try #require(sink)
    let session = try SessionFixture(change: change, output: try #require(source))
    capture.open()
    defer {
      session.streams.close()
      capture.close()
    }
    let start = ContinuousClock.now
    let timing = PhoneReadTiming(start: start, deadline: start.advanced(by: .seconds(10)))
    session.streams.open(timing: changing ? nil : timing)
    session.ready()
    let replies = sample(baseline)
    for frame in replies.prefix(4) { try session.deliver(frame.encoded) }
    #expect(session.streams.timeout == .pendingQuery(4))
    try #require(!session.output.hasSpaceAvailable)
    var buffer = [UInt8](repeating: 0, count: 256)
    let prefix = capture.read(&buffer, maxLength: buffer.count)
    try #require(prefix == 84 && session.output.hasSpaceAvailable)
    #expect(try session.streams.checkedResult(at: start.advanced(by: .seconds(11))) == nil)
    #expect(!capture.hasBytesAvailable)
    #expect(try session.streams.checkedResult() == nil)
    #expect(try session.streams.checkedResult() == nil)
    if changing {
      #expect(!capture.hasBytesAvailable)
      return
    }
    #expect(session.streams.timeout == .noReply(4))
    let summary = timing.report()
    #expect(summary.contains("r4=") && summary.contains("resumed="))
    #expect(summary.components(separatedBy: "q5=").count == 2)
    try #require(capture.hasBytesAvailable)
    let remaining = buffer.withUnsafeMutableBufferPointer {
      capture.read($0.baseAddress!.advanced(by: prefix), maxLength: $0.count - prefix)
    }
    try #require(remaining > 0)
    var decoder = MDRFrame.Decoder()
    let frames = try buffer.prefix(prefix + remaining).compactMap { try decoder.append($0) }
    #expect(frames.filter { $0.table == 1 }.count == 4)
    #expect(
      frames.filter { $0.table == 12 }.map(\.payload) == [
        [0, 0], [4, 1], [4, 2], [6, 0], [0xe6, 9],
      ])
    for frame in replies.dropFirst(4) { try session.deliver(frame.encoded) }
    #expect(try session.streams.checkedResult() == baseline.reading)
  }

  @Test(arguments: Mode.allCases, Mode.allCases)
  @MainActor func phoneSwitchNeedsFreshReadAndFullReadback(from: Mode, to: Mode) throws {
    let baseline = snapshot(from)
    var session = PhoneModeExchange(change: PhoneModeChange(previous: baseline, target: to))
    try receive(baseline, into: &session)
    let codes: [Mode: UInt8] = [.voice: 6, .leakage: 7, .background: 9]
    if from != to {
      for (mode, enabled) in [(from, false), (to, true)] where mode != .standard {
        let sent = try drain(&session)
        let code = try #require(codes[mode])
        let command = try #require(sent.first)
        #expect(sent.count == 1)
        #expect(
          command.payload == [0xe8, code, enabled ? 0 : 1] + (mode == .background ? [2] : []))
        #expect(session.reading == nil)
        try acknowledge(command, in: &session)
      }
      #expect(session.timeout == .unconfirmed)
      #expect(session.beginReadback(at: .now) == false)
      let notice = MDRFrame(table: 12, sequence: 1, payload: [0xe9, 6, 0])
      try session.receive(notice.encoded[...])
      #expect(try drain(&session).isEmpty)
      #expect(session.reading == nil)
      #expect(session.beginReadback(at: .now.advanced(by: .seconds(1))) == true)
      #expect(session.beginReadback(at: .now.advanced(by: .seconds(2))) == false)
      try receive(snapshot(to), into: &session)
    }
    #expect(session.reading == nil)
    #expect(try drain(&session).isEmpty)
    #expect(session.reading == snapshot(to).reading)
  }

  @Test @MainActor func phoneSwitchRejectsStaleReadAndWrongVerification() throws {
    let baseline = snapshot(.standard)
    let change = PhoneModeChange(previous: baseline, target: .background)
    for stale in [
      snapshot(.voice), snapshot(.standard, distance: 1), snapshot(.standard, firmware: "2.0.4"),
    ] {
      var session = PhoneModeExchange(change: change)
      #expect(throws: ClipFailure.inconsistent) { try receive(stale, into: &session) }
      #expect(try drain(&session).isEmpty)
    }
    for invalid in [
      snapshot(.standard), snapshot(.background, distance: 1),
      snapshot(.background, firmware: "2.0.4"),
    ] {
      var session = PhoneModeExchange(change: change)
      try receive(baseline, into: &session)
      let command = try #require(try drain(&session).first)
      try acknowledge(command, in: &session)
      #expect(session.beginReadback(at: .now.advanced(by: .seconds(1))) == true)
      #expect(throws: ClipFailure.inconsistent) { try receive(invalid, into: &session) }
      #expect(session.reading == nil)
      #expect(try drain(&session).isEmpty)
    }
  }

  @Test @MainActor func phoneSwitchRejectsAckBeforeCommandSubmission() throws {
    let change = PhoneModeChange(previous: snapshot(.voice), target: .background)
    var session = PhoneModeExchange(change: change)
    try receive(change.previous, into: &session)
    try session.flush { $0.count - 1 }
    let premature = MDRFrame(table: 1, sequence: 0, payload: [])
    #expect(throws: ClipFailure.inconsistent) { try session.receive(premature.encoded[...]) }
    #expect(session.beginReadback(at: .now.advanced(by: .seconds(1))) == false)
    #expect(session.reading == nil)
  }

  @Test @MainActor func phoneSwitchRejectsSplitAckThatStartedBeforeCommand() throws {
    let change = PhoneModeChange(previous: snapshot(.voice), target: .background)
    var session = PhoneModeExchange(change: change)
    try receive(change.previous, into: &session)
    let ack = MDRFrame(table: 1, sequence: 0, payload: []).encoded
    try session.receive(ack.prefix(3))
    #expect(try drain(&session).map(\.payload) == [[0xe8, 6, 1]])
    #expect(throws: ClipFailure.malformed) { try session.receive(ack.dropFirst(3)) }
    #expect(try drain(&session).isEmpty)
    #expect(!session.acknowledgedChange && session.reading == nil)
  }

  @Test @MainActor func phoneSwitchLeavesTimeForReadbackEvenWhenOutputStalls() throws {
    let change = PhoneModeChange(previous: snapshot(.voice), target: .background)
    var session = PhoneModeExchange(change: change)
    try receive(change.previous, into: &session)
    let ack = MDRFrame(table: 1, sequence: 1, payload: []).encoded
    var sent: [UInt8] = []
    try session.flush {
      guard sent.isEmpty else { return 0 }
      sent += $0.prefix(ack.count)
      return sent.count
    }
    #expect(sent == ack)
    #expect(throws: PhoneReadFailure.tooLate) {
      try session.flush(deadline: .now.advanced(by: .seconds(2))) {
        Issue.record("No setting command should leave the queue")
        return $0.count
      }
    }
  }

  @Test @MainActor func phoneSwitchUsesOneStreamPairThroughVerification() throws {
    let change = PhoneModeChange(previous: snapshot(.standard), target: .background)
    let start = ContinuousClock.now
    let attempt = PhoneModeAttempt(deadline: start.advanced(by: .seconds(10)), change: change)
    defer { attempt.close() }
    let session = try SessionFixture(change: change)
    _ = try attempt.poll(at: start, connectionID: 5) { session.streams }
    session.ready()
    func tick(_ seconds: Int) throws -> ClipReading? {
      try attempt.poll(at: start.advanced(by: .seconds(seconds)), connectionID: 5) {
        throw PhoneReadFailure.session
      }
    }
    for reply in sample(change.previous) { try session.deliver(reply.encoded) }
    try session.deliver(MDRFrame(table: 1, sequence: 0, payload: []).encoded)
    #expect(try tick(0) == nil)
    #expect(try tick(1) == nil)
    for reply in sample(snapshot(.background)) { try session.deliver(reply.encoded) }
    #expect(try tick(2) == snapshot(.background).reading)
    var decoder = MDRFrame.Decoder()
    let frames = try #require(session.sent).compactMap { try decoder.append($0) }
    #expect(frames.filter { $0.payload.first == 0xe8 }.map(\.payload) == [[0xe8, 9, 0, 2]])
    #expect(frames.filter { $0.payload == [0, 0] }.count == 2)
    #expect(!attempt.reopened)
  }

  @Test @MainActor func phoneSwitchNeverReopensOrFollowsAnotherAccessory() throws {
    let change = PhoneModeChange(previous: snapshot(.voice), target: .leakage)
    let start = ContinuousClock.now
    let attempt = PhoneModeAttempt(deadline: start.advanced(by: .seconds(10)), change: change)
    defer { attempt.close() }
    let session = try SessionFixture(change: change)
    _ = try attempt.poll(at: start, connectionID: 5) { session.streams }
    session.ready()
    for offset in [4, 5, 9] {
      _ = try attempt.poll(at: start.advanced(by: .seconds(offset)), connectionID: 5) {
        throw PhoneReadFailure.session
      }
    }
    #expect(!attempt.reopened && session.sent == Data(ClipQuery().request.encoded))
    for id in [nil, 6] as [Int?] {
      #expect(throws: PhoneReadFailure.lostAccessory) {
        try attempt.poll(at: start.advanced(by: .seconds(9)), connectionID: id) {
          throw PhoneReadFailure.session
        }
      }
    }
  }

  @Test(
    arguments: [UInt8(0), UInt8(1)],
    [(Mode.standard, Mode.background), (.standard, .voice), (.leakage, .background)])
  @MainActor func phoneKeepsOneSessionAcrossReadTapAndRefresh(
    firstSequence: UInt8, transition: (Mode, Mode)
  ) throws {
    let standby = PhoneModeStandby()
    defer { standby.release() }
    let session = try SessionFixture()
    let (from, to) = transition
    let baseline = snapshot(from)
    let target = snapshot(to)
    let change = PhoneModeChange(previous: baseline, target: to)
    var commands: [[UInt8]] = []
    if from == .leakage { commands.append([0xe8, 7, 1]) }
    commands.append(to == .voice ? [0xe8, 6, 0] : [0xe8, 9, 0, 2])
    let start = ContinuousClock.now
    var opens = 0
    var completions = 0
    func begin(_ operation: PhoneModeChange?) throws -> PhoneModeAttempt {
      let deadline = ContinuousClock.now.advanced(by: .seconds(10))
      let attempt = PhoneModeAttempt(deadline: deadline, change: operation)
      _ = try attempt.poll(at: .now, connectionID: 5) {
        if let retained = try standby.take(
          route: "output", id: 5, change: operation, deadline: deadline,
          wake: { completions += 1 })
        {
          return retained
        }
        opens += 1
        return session.streams
      }
      return attempt
    }
    func finish(_ attempt: PhoneModeAttempt, _ value: PhoneModeSnapshot) throws {
      for frame in sample(value) { try session.deliver(frame.encoded) }
      let result = try attempt.poll(at: start.advanced(by: .seconds(2)), connectionID: 5) {
        throw PhoneReadFailure.session
      }
      #expect(result == value.reading)
      attempt.keepSession(in: standby, route: "output")
      attempt.close()
      #expect(session.input.streamStatus != .closed)
    }
    if firstSequence == 1 { session.streams.open(recoveringWith: 1) }
    let initial = try begin(nil)
    session.ready()
    try finish(initial, baseline)
    let before = try #require(session.sent)
    let notice = MDRFrame(table: 14, sequence: 1, payload: [0xa9, 0, 0])
    try session.deliver(notice.encoded)
    #expect(session.sent == before + Data(MDRFrame(table: 1, sequence: 0, payload: []).encoded))
    let switching = try begin(change)
    #expect(change.failure == .beforeChange)
    for frame in sample(baseline) { try session.deliver(frame.encoded) }
    for index in commands.indices {
      #expect(change.failure == .unconfirmed)
      let sequence = firstSequence ^ UInt8(index % 2)
      try session.deliver(MDRFrame(table: 1, sequence: sequence ^ 1, payload: []).encoded)
    }
    #expect(change.failure == .verifyingChange)
    _ = try switching.poll(at: start.advanced(by: .seconds(1)), connectionID: 5) {
      throw PhoneReadFailure.session
    }
    try finish(switching, target)
    try finish(begin(nil), target)
    #expect(opens == 1 && completions == 2)
    var decoder = MDRFrame.Decoder()
    let requests = try #require(session.sent).compactMap { try decoder.append($0) }
      .filter { $0.table == 12 }
    #expect(requests.count == 4 * 7 + commands.count)
    #expect(requests.map(\.sequence) == requests.indices.map { UInt8($0 % 2) ^ firstSequence })
    #expect(requests.filter { $0.payload.first == 0xe8 }.map(\.payload) == commands)
    standby.release()
    #expect(session.input.streamStatus == .closed && session.output.streamStatus == .closed)
  }

  @Test @MainActor func phoneUsesZeroOnFreshReadAfterSilentRetainedOne() throws {
    let first = try SessionFixture()
    first.streams.open()
    first.ready()
    for frame in sample(snapshot(.standard)) { try first.deliver(frame.encoded) }
    let start = ContinuousClock.now
    let deadline = start.advanced(by: .seconds(10))
    let standby = PhoneModeStandby()
    defer { standby.release() }
    standby.keep(first.streams, route: "output", id: 5)
    let attempt = PhoneModeAttempt(deadline: deadline)
    defer { attempt.close() }
    _ = try attempt.poll(at: start, connectionID: 5) {
      try #require(
        try standby.take(route: "output", id: 5, change: nil, deadline: deadline, wake: {}))
    }
    let one = MDRFrame(table: 12, sequence: 1, payload: [0, 0]).encoded
    #expect(try #require(first.sent).suffix(one.count) == Data(one))
    _ = try attempt.poll(at: start.advanced(by: .seconds(4)), connectionID: 5) {
      throw PhoneReadFailure.session
    }
    let second = try SessionFixture()
    _ = try attempt.poll(at: start.advanced(by: .seconds(5)), connectionID: 5) { second.streams }
    second.ready()
    #expect(attempt.reopened && second.sent == Data(ClipQuery().request.encoded))
  }

  @Test(arguments: ["expired", "route", "accessory", "ended", "cancelled"])
  @MainActor func phoneReleasesInvalidIdleSessions(reason: String) throws {
    let session = try SessionFixture()
    let standby = PhoneModeStandby()
    defer { standby.release() }
    let baseline = snapshot(.standard)
    session.streams.open()
    session.ready()
    for reply in sample(baseline) { try session.deliver(reply.encoded) }
    let expiry = ContinuousClock.now.advanced(by: .seconds(reason == "expired" ? -1 : 60))
    standby.keep(session.streams, route: "output", id: 5, until: expiry)
    if reason == "ended" { session.streams.stream(session.input, handle: .endEncountered) }
    let change = PhoneModeChange(previous: baseline, target: .background)
    if reason == "cancelled" { change.cancel() }
    let retained = try? standby.take(
      route: reason == "route" ? "other" : "output", id: reason == "accessory" ? 6 : 5,
      change: change, deadline: .now.advanced(by: .seconds(10)), wake: {})
    #expect(retained == nil)
    #expect(session.input.streamStatus == .closed && session.output.streamStatus == .closed)
  }

  @Test @MainActor func phoneStandbyClosesWhenReaderLosesForegroundOrOutput() async {
    @MainActor final class Route { var id = "output" }
    var releases = 0
    let current = Route()
    let reader = PhoneModeReader(
      route: { current.id }, releaseSession: { releases += 1 },
      query: { _, _ in snapshot(.standard) })
    reader.refresh(active: true)
    reader.read()
    await reader.waitUntilIdle()
    #expect(releases == 0)
    current.id = "other"
    reader.refresh(active: true)
    #expect(releases == 1 && reader.status == .idle)
    reader.refresh(active: false)
    #expect(releases == 2)
  }

  @Test @MainActor func phoneHandoffsToSameRouteRequireFreshModeEachTime() async {
    @MainActor final class Route { var id: String? = "clip" }
    let output = Route()
    var releases = 0
    var attempts = 0
    let timeout = PhoneReadFailure.noReply(4, .acknowledgement)
    let reader = PhoneModeReader(
      route: { output.id }, releaseSession: { releases += 1 },
      query: { _, change in
        #expect(change == nil)
        attempts += 1
        if attempts == 2 { throw timeout }
        return snapshot(attempts == 1 ? .voice : .standard, id: attempts)
      })
    reader.refresh(active: true)
    reader.read()
    await reader.waitUntilIdle()
    #expect(reader.status == .result(.voice))
    for round in 1...2 {
      output.id = nil
      reader.refresh(active: true)
      #expect(reader.status == .idle && !reader.status.canChange)
      reader.refresh(active: false)
      output.id = "clip"
      reader.refresh(active: true)
      reader.readOnFirstActivation()
      reader.select(.background)
      await reader.waitUntilIdle()
      #expect(reader.status == .idle && attempts == round)
      reader.read()
      await reader.waitUntilIdle()
      if round == 1 {
        #expect(reader.status == .failure(timeout.message))
        #expect(!reader.status.canChange && reader.status.confirmed == nil)
      }
    }
    #expect(reader.status == .result(.standard))
    #expect(attempts == 3 && releases == 3)
  }

  @Test(arguments: [0, 4])
  @MainActor func phoneShortcutReturnsRecoverAfterAnUnansweredQuery(_ count: Int) async throws {
    let clip = Output(name: "LinkBuds Clip", bluetooth: true, current: true)
    let speaker = Output(name: "iPhone", bluetooth: false, current: true)
    var output = ClipState()
    var handoff = PhoneHandoff()
    var attempts = 0
    let reader = PhoneModeReader(
      route: { "same-clip" },
      query: { _, change in
        #expect(change == nil)
        attempts += 1
        var exchange = PhoneModeExchange()
        let value = snapshot(attempts == 2 ? .voice : .background)
        if attempts == 1 {
          for reply in sample(value).prefix(count) {
            _ = try drain(&exchange)
            try exchange.receive(reply.encoded[...])
          }
          _ = try drain(&exchange)
          throw exchange.timeout
        }
        try receive(value, into: &exchange)
        _ = try drain(&exchange)
        let reading = try #require(exchange.reading)
        return PhoneModeSnapshot(
          reading: reading, connectionID: value.connectionID, reopened: false)
      })
    output.refresh { [clip] }
    reader.refresh(active: output.singleClipOutput)
    reader.read()
    await reader.waitUntilIdle()
    let expected: PhoneReadFailure = count == 0 ? .silence : .noReply(count)
    #expect(reader.status == .failure(expected.message))
    var previous: URL?
    for (index, mode) in [Mode.voice, .background].enumerated() {
      output.refresh { [speaker] }
      reader.refresh(active: output.singleClipOutput)
      let pending = handoff.begin(
        enabled: true, active: true, output: output, busy: reader.status.pending)
      let request = try #require(pending)
      if let previous {
        let accepted = handoff.handle(previous)
        #expect(!accepted)
      }
      previous = request.callback(.error)
      // Exercise both orders of the system callback and route notification.
      if index == 0 {
        let accepted = handoff.handle(request.callback(.success))
        #expect(accepted)
        handoff.observe(output)
        #expect(handoff.request == request)
      }
      output.refresh { [clip] }
      handoff.observe(output)
      reader.refresh(active: output.singleClipOutput)
      let late = handoff.handle(request.callback(.success))
      #expect(!late && handoff == PhoneHandoff())
      reader.select(.leakage)
      await reader.waitUntilIdle()
      #expect(reader.status == .idle && attempts == index + 1)
      reader.read()
      await reader.waitUntilIdle()
      #expect(reader.status == .result(mode) && attempts == index + 2)
    }
  }

  @Test @MainActor func phoneStandbyExpiresWithoutFurtherInput() async throws {
    let session = try SessionFixture()
    let standby = PhoneModeStandby()
    defer { standby.release() }
    session.streams.open()
    session.ready()
    for reply in sample(snapshot(.standard)) { try session.deliver(reply.encoded) }
    standby.keep(session.streams, route: "output", id: 5, until: .now)
    for _ in 0..<100 where session.input.streamStatus != .closed { await Task.yield() }
    #expect(session.input.streamStatus == .closed && session.output.streamStatus == .closed)
  }

  @Test @MainActor func phoneSwitchRequiresTapAndNeverQueuesASecondTarget() async {
    var targets: [Mode?] = []
    let reader = PhoneModeReader(
      readOnLaunch: true, route: { "route" },
      query: { _, change in
        targets.append(change?.target)
        if change?.target == .voice { throw ClipFailure.writeTimeout }
        return snapshot(change?.target ?? .standard)
      })
    reader.refresh(active: true)
    reader.select(.voice)
    reader.readOnFirstActivation()
    reader.select(.leakage)
    await reader.waitUntilIdle()
    #expect(reader.status == .result(.standard))
    reader.select(.standard)
    reader.select(.background)
    reader.read()
    reader.select(.leakage)
    #expect(reader.status == .switching(.background))
    #expect(reader.status.confirmed == nil && !reader.status.canChange)
    await reader.waitUntilIdle()
    #expect(reader.status == .result(.background))
    reader.select(.voice)
    await reader.waitUntilIdle()
    #expect(reader.status == .failure(PhoneReadFailure.beforeChange.message))
    reader.select(.leakage)
    reader.refresh(active: false)
    reader.refresh(active: true)
    reader.readOnFirstActivation()
    await reader.waitUntilIdle()
    #expect(targets == [nil, .background, .voice])
    #expect(reader.status == .idle)
  }

  @Test @MainActor func phoneSwitchDropsLateSuccessOnDeactivation() async throws {
    var pending: CheckedContinuation<PhoneModeSnapshot, Never>?
    var operation: PhoneModeChange?
    let reader = PhoneModeReader(
      route: { "route" },
      query: { _, change in
        guard let change else { return snapshot(.voice) }
        operation = change
        return await withCheckedContinuation { pending = $0 }
      })
    reader.refresh(active: true)
    reader.read()
    await reader.waitUntilIdle()
    reader.select(.background)
    for _ in 0..<100 where pending == nil { await Task.yield() }
    let waiting = try #require(pending)
    reader.refresh(active: false)
    reader.refresh(active: true)
    #expect(operation?.cancelled == true)
    waiting.resume(returning: snapshot(.background))
    await Task.yield()
    #expect(reader.status == .idle)
  }

  @Test @MainActor func phoneSwitchAcceptsCompatibleFirmwareAndRejectsMismatches() async {
    let prior = snapshot(.background, firmware: "3.1.0")
    let valid = snapshot(.voice, firmware: "3.1.0")
    for returned in [
      valid, snapshot(.voice, firmware: "3.1.0", id: 6), snapshot(.voice),
      snapshot(.voice, firmware: "3.1.0", distance: 0), snapshot(.leakage, firmware: "3.1.0"),
    ] {
      var requests = 0
      let reader = PhoneModeReader(
        route: { "route" },
        query: { _, change in
          requests += 1
          return change == nil ? prior : returned
        })
      reader.refresh(active: true)
      reader.read()
      await reader.waitUntilIdle()
      #expect(reader.status == .result(.background))
      reader.select(.voice)
      await reader.waitUntilIdle()
      let matches = returned.connectionID == valid.connectionID && returned.reading == valid.reading
      #expect(
        reader.status
          == (matches ? .result(.voice) : .failure(PhoneReadFailure.unconfirmed.message)))
      #expect(requests == 2)
    }
  }
#endif
