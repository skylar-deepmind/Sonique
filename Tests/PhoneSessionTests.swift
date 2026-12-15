#if DEBUG
  import Foundation
  import Testing
  @testable import SoniqueKit

  @MainActor final class SessionFixture {
    let input: InputStream
    let output: OutputStream
    let streams: PhoneModeStreams
    private let sender: OutputStream

    init(change: PhoneModeChange? = nil, output: OutputStream = .toMemory()) throws {
      self.output = output
      var source: InputStream?
      var sink: OutputStream?
      Stream.getBoundStreams(withBufferSize: 4096, inputStream: &source, outputStream: &sink)
      input = try #require(source)
      sender = try #require(sink)
      streams = PhoneModeStreams(
        input: input, output: output, change: change, validate: {}, wake: {})
      sender.open()
    }

    func ready() {
      streams.stream(output, handle: .openCompleted)
      streams.stream(input, handle: .openCompleted)
      streams.stream(output, handle: .hasSpaceAvailable)
    }

    var sent: Data? {
      output.property(forKey: .dataWrittenToMemoryStreamKey) as? Data
    }

    func deliver(_ bytes: [UInt8], signal: Bool = true) throws {
      let written = sender.write(bytes, maxLength: bytes.count)
      try #require(written == bytes.count && input.hasBytesAvailable)
      if signal { streams.stream(input, handle: .hasBytesAvailable) }
    }
  }

  @Test @MainActor func phoneTimingSeparatesLateSubmissionFromAReplacement() throws {
    let start = ContinuousClock.now.advanced(by: .seconds(-4))
    let deadline = start.advanced(by: .seconds(10))
    let timing = PhoneReadTiming(start: start, deadline: deadline)
    let attempt = PhoneModeAttempt(deadline: deadline, timing: timing)
    defer { attempt.close() }
    let first = try SessionFixture()
    func tick(_ offset: Int) throws {
      _ = try attempt.poll(
        at: start.advanced(by: .milliseconds(offset)),
        connectionID: offset == 0 ? nil : 27
      ) { first.streams }
    }
    try tick(0)
    try tick(3500)
    try tick(3700)
    first.ready()
    first.ready()
    try tick(5900)
    try tick(6100)
    try tick(9000)
    #expect(throws: PhoneReadFailure.silence) { try tick(10000) }
    #expect(!attempt.reopened)
    #expect(first.sent == Data(ClipQuery().request.encoded))
    let line = timing.report(at: deadline)
    #expect(line.hasPrefix("Sonique read ms: accessory=3500 opening=3700 output="))
    #expect(line.components(separatedBy: " sent=").count == 2)
    #expect(line.hasSuffix("budget=6100 left=3900 check=5900 end=10000"))
    #expect(!line.contains("received=") && !line.contains("retry="))
  }

  @Test @MainActor func phoneTimingRecordsTheFirstEventPerSessionOnly() {
    let start = ContinuousClock.now
    let timing = PhoneReadTiming(start: start, deadline: start.advanced(by: .seconds(10)))
    for (offset, event) in [
      (0, PhoneReadTiming.Event.accessory), (10, .input), (11, .input), (12, .output),
      (20, .sent), (3020, .retry), (3820, .opening), (3840, .sent), (4000, .received),
      (4001, .received), (5000, .verified),
    ] {
      timing.record(event, at: start.advanced(by: .milliseconds(offset)))
    }
    #expect(
      timing.report(at: start.advanced(by: .seconds(5)))
        == "Sonique read ms: accessory=0 input=10 output=12 sent=20 left=9980 retry=3020 left=6980 second opening=3820 sent=3840 left=6160 received=4000 verified=5000 end=5000"
    )
  }

  @Test @MainActor func phoneLateServiceMustRemainAvailableBeforeOpening() throws {
    let start = ContinuousClock.now
    let attempt = PhoneModeAttempt(deadline: start.advanced(by: .seconds(10)))
    defer { attempt.close() }
    let session = try SessionFixture()
    var opened = 0
    func tick(_ milliseconds: Int, _ id: Int?) throws {
      _ = try attempt.poll(at: start.advanced(by: .milliseconds(milliseconds)), connectionID: id) {
        opened += 1
        return session.streams
      }
    }
    try tick(0, nil)
    try tick(100, 1)
    try tick(180, 1)
    #expect(opened == 0)
    try tick(250, nil)
    try tick(400, 1)
    try tick(599, 1)
    #expect(opened == 0)
    try tick(600, 1)
    #expect(opened == 1 && !attempt.reopened)
    session.ready()
    #expect(session.sent == Data(ClipQuery().request.encoded))
    try tick(800, 1)
    #expect(opened == 1)
    #expect(throws: PhoneReadFailure.lostAccessory) { try tick(900, nil) }
  }

  @Test @MainActor func phoneLateServiceRejectsReplacementAcrossGap() throws {
    let start = ContinuousClock.now
    let attempt = PhoneModeAttempt(deadline: start.advanced(by: .seconds(10)))
    defer { attempt.close() }
    func tick(_ offset: Int, _ id: Int?) throws {
      _ = try attempt.poll(at: start.advanced(by: .seconds(offset)), connectionID: id) {
        throw PhoneReadFailure.session
      }
    }
    try tick(0, nil)
    try tick(1, 1)
    try tick(2, nil)
    #expect(throws: PhoneReadFailure.lostAccessory) { try tick(3, 2) }
  }

  @Test @MainActor func phoneLateServiceCannotExtendDeadline() throws {
    let deadline = ContinuousClock.now.advanced(by: .seconds(10))
    let attempt = PhoneModeAttempt(deadline: deadline)
    defer { attempt.close() }
    _ = try attempt.poll(at: .now, connectionID: nil) { throw PhoneReadFailure.session }
    _ = try attempt.poll(at: deadline.advanced(by: .milliseconds(-100)), connectionID: 1) {
      throw PhoneReadFailure.session
    }
    #expect(throws: ClipFailure.timeout) {
      try attempt.poll(at: deadline, connectionID: 1) { throw PhoneReadFailure.session }
    }
  }

  @Test @MainActor func phoneCompletesAllChecksInFreshSessionAfterSilence() throws {
    let start = ContinuousClock.now
    let attempt = PhoneModeAttempt(deadline: start.advanced(by: .seconds(10)))
    defer { attempt.close() }
    let first = try SessionFixture()
    let second = try SessionFixture()
    var opened = 0
    func tick(_ time: ContinuousClock.Instant) throws -> ClipReading? {
      try attempt.poll(at: time, connectionID: 1) {
        opened += 1
        return opened == 1 ? first.streams : second.streams
      }
    }
    _ = try tick(start)
    first.ready()
    let initial = Data(ClipQuery().request.encoded)
    #expect(first.sent == initial)
    _ = try tick(start.advanced(by: .milliseconds(2999)))
    #expect(first.sent == initial)
    let silent = ContinuousClock.now.advanced(by: .seconds(3))
    _ = try tick(silent)
    #expect(first.input.streamStatus == .closed && first.output.streamStatus == .closed)
    _ = try tick(silent.advanced(by: .milliseconds(799)))
    #expect(opened == 1)
    let fresh = silent.advanced(by: .milliseconds(800))
    _ = try tick(fresh)
    #expect(opened == 2 && attempt.reopened)
    second.ready()
    let alternate = MDRFrame(table: 12, sequence: 1, payload: [0, 0])
    #expect(second.sent == Data(alternate.encoded))
    first.streams.stream(first.input, handle: .errorOccurred)
    let replies: [[UInt8]] = [
      [1, 0, 3, 0, 0, 0], [5, 1, 13] + Array("LinkBuds Clip".utf8),
      [5, 2, 5] + Array("2.0.3".utf8), [7, 0, 4, 0xe6, 0, 0xeb, 0, 0xe8, 0, 0xe9, 0],
      [0xe7, 9, 1, 0], [0xe7, 6, 0], [0xe7, 7, 1],
    ]
    for (index, payload) in replies.enumerated() {
      #expect(try tick(fresh) == nil)
      var decoder = MDRFrame.Decoder()
      let requests = try #require(second.sent).compactMap { try decoder.append($0) }
        .filter { $0.table == 12 }
      try #require(requests.count == index + 1)
      try #require(requests.last?.sequence == UInt8((index + 1) % 2))
      #expect(!requests.contains { $0.payload.first == 0xe8 })
      try second.deliver(MDRFrame(table: 12, sequence: UInt8(index % 2), payload: payload).encoded)
    }
    #expect(try tick(fresh)?.mode == .voice)
    #expect(opened == 2)
  }

  @Test @MainActor func phoneNeverOpensAThirdSessionOrExtendsTheDeadline() throws {
    let start = ContinuousClock.now
    let deadline = start.advanced(by: .seconds(10))
    let attempt = PhoneModeAttempt(deadline: deadline)
    defer { attempt.close() }
    var sessions: [SessionFixture] = []
    for offset in [0, 4, 5, 9] {
      _ = try attempt.poll(at: start.advanced(by: .seconds(offset)), connectionID: 2) {
        let session = try SessionFixture()
        sessions.append(session)
        return session.streams
      }
      if offset == 0 || offset == 5 { sessions.last?.ready() }
    }
    #expect(sessions.count == 2)
    #expect(throws: PhoneReadFailure.silentAfterReopen) {
      try attempt.poll(at: deadline, connectionID: 2) { throw PhoneReadFailure.session }
    }
  }

  @Test @MainActor func phoneIgnoresPendingRecoveryAfterCancellation() async throws {
    let start = ContinuousClock.now
    let attempt = PhoneModeAttempt(deadline: start.advanced(by: .seconds(10)))
    defer { attempt.close() }
    let first = try SessionFixture()
    _ = try attempt.poll(at: start, connectionID: 1) { first.streams }
    first.ready()
    _ = try attempt.poll(at: start.advanced(by: .seconds(4)), connectionID: 1) { first.streams }
    let pending = Task { @MainActor in
      try attempt.poll(at: start.advanced(by: .seconds(5)), connectionID: 1) {
        throw PhoneReadFailure.session
      }
    }
    pending.cancel()
    await #expect(throws: CancellationError.self) { try await pending.value }
    #expect(!attempt.reopened)
  }

  @Test @MainActor func phoneDoesNotReplaceIfInputIsPendingOrTimeIsShort() throws {
    for pending in [true, false] {
      let start = ContinuousClock.now
      let attempt = PhoneModeAttempt(deadline: start.advanced(by: .seconds(10)))
      defer { attempt.close() }
      let first = try SessionFixture()
      _ = try attempt.poll(at: start, connectionID: 3) { first.streams }
      first.ready()
      if pending { try first.deliver([0x3e], signal: false) }
      let now = start.advanced(by: .seconds(pending ? 4 : 7))
      _ = try attempt.poll(at: now, connectionID: 3) { throw PhoneReadFailure.session }
      #expect(first.input.streamStatus != .closed)
      let expected = pending ? PhoneReadFailure.pendingInput : .silence
      #expect(first.streams.deadlineFailure == expected)
      #expect(throws: expected) {
        try attempt.poll(at: start.advanced(by: .seconds(10)), connectionID: 3) {
          throw PhoneReadFailure.session
        }
      }
      #expect(!attempt.reopened)
      #expect(first.sent == Data(ClipQuery().request.encoded))
    }
  }

  @Test @MainActor func phoneReleasesOldReaderBeforeOpeningAnother() throws {
    let start = ContinuousClock.now
    let attempt = PhoneModeAttempt(deadline: start.advanced(by: .seconds(10)))
    defer { attempt.close() }
    weak var original: PhoneModeStreams?
    do {
      let first = try SessionFixture()
      original = first.streams
      _ = try attempt.poll(at: start, connectionID: 1) { first.streams }
      first.ready()
    }
    _ = try attempt.poll(at: start.advanced(by: .seconds(4)), connectionID: 1) {
      throw PhoneReadFailure.session
    }
    #expect(original == nil)
    #expect(throws: PhoneReadFailure.reopenFailed) {
      try attempt.poll(at: start.advanced(by: .seconds(5)), connectionID: 1) {
        throw PhoneReadFailure.session
      }
    }
    attempt.close()
    #expect(throws: ClipFailure.disconnected) {
      try attempt.poll(at: start.advanced(by: .seconds(6)), connectionID: 1) {
        throw PhoneReadFailure.session
      }
    }
  }

  @Test(arguments: [nil, 2] as [Int?])
  @MainActor func phoneAbortsRecoveryOnLossOrReplacement(_ replacement: Int?) throws {
    let start = ContinuousClock.now
    let attempt = PhoneModeAttempt(deadline: start.advanced(by: .seconds(10)))
    defer { attempt.close() }
    let first = try SessionFixture()
    _ = try attempt.poll(at: start, connectionID: 1) { first.streams }
    first.ready()
    _ = try attempt.poll(at: start.advanced(by: .seconds(4)), connectionID: 1) { first.streams }
    #expect(throws: PhoneReadFailure.lostAccessory) {
      try attempt.poll(at: start.advanced(by: .seconds(5)), connectionID: replacement) {
        throw PhoneReadFailure.session
      }
    }
  }

  @Test @MainActor func phoneEarlyNotificationPreventsReplacementAndCannotConfirmVersion() throws {
    let start = ContinuousClock.now
    let deadline = start.advanced(by: .seconds(10))
    let attempt = PhoneModeAttempt(deadline: deadline)
    defer { attempt.close() }
    let session = try SessionFixture()
    _ = try attempt.poll(at: start, connectionID: 1) { session.streams }
    session.streams.stream(session.input, handle: .openCompleted)
    try session.deliver(MDRFrame(table: 14, sequence: 1, payload: [1]).encoded)
    session.streams.stream(session.output, handle: .openCompleted)
    #expect(session.streams.deadlineFailure == .earlyInput)
    for delay in [4, 5] {
      _ = try attempt.poll(at: start.advanced(by: .seconds(delay)), connectionID: 1) {
        throw PhoneReadFailure.session
      }
    }
    #expect(!attempt.reopened && session.input.streamStatus != .closed)
    let ack = MDRFrame(table: 1, sequence: 0, payload: [])
    #expect(session.sent == Data(ClipQuery().request.encoded + ack.encoded))
    try session.deliver([0x3e], signal: false)
    #expect(throws: PhoneReadFailure.pendingInput) {
      try attempt.poll(at: deadline, connectionID: 1) { throw PhoneReadFailure.session }
    }
  }

  @Test @MainActor func phoneAcknowledgedVersionCanRetryOnceOnSameStreams() throws {
    let start = ContinuousClock.now
    let attempt = PhoneModeAttempt(deadline: start.advanced(by: .seconds(10)))
    defer { attempt.close() }
    let first = try SessionFixture()
    func tick(_ offset: Int) throws {
      _ = try attempt.poll(at: start.advanced(by: .seconds(offset)), connectionID: 1) {
        guard offset == 0 else { throw PhoneReadFailure.session }
        return first.streams
      }
    }
    try tick(0)
    first.ready()
    let version = ClipQuery().request
    let notice = MDRFrame(table: 14, sequence: 0, payload: [1])
    let ack = MDRFrame(table: 1, sequence: 1, payload: [])
    try first.deliver(ack.encoded + notice.encoded)
    try tick(1)
    #expect(first.sent == Data(version.encoded + ack.encoded))
    try tick(4)
    let second = MDRFrame(table: 12, sequence: 1, payload: version.payload)
    #expect(first.sent == Data(version.encoded + ack.encoded + second.encoded))
    try tick(6)
    #expect(!attempt.reopened)
    try first.deliver(MDRFrame(table: 12, sequence: 1, payload: [1, 0, 3, 0, 0, 0]).encoded)
    let model = MDRFrame(table: 12, sequence: 0, payload: [4, 1])
    #expect(first.sent?.suffix(model.encoded.count) == Data(model.encoded))
  }

  @Test @MainActor func phoneNeverReplacesOnInputOrPartialSetup() throws {
    let cases: [[UInt8]] = [
      [], [0x3e], MDRFrame(table: 1, sequence: 1, payload: []).encoded,
      MDRFrame(table: 14, sequence: 0, payload: [1]).encoded,
      MDRFrame(table: 12, sequence: 0, payload: [1, 0, 3, 0, 0, 0]).encoded,
    ]
    for bytes in cases {
      let start = ContinuousClock.now
      let attempt = PhoneModeAttempt(deadline: start.advanced(by: .seconds(10)))
      defer { attempt.close() }
      let first = try SessionFixture()
      _ = try attempt.poll(at: start, connectionID: 1) { first.streams }
      if !bytes.isEmpty {
        first.ready()
        try first.deliver(bytes)
      }
      for delay in [4, 5] {
        _ = try attempt.poll(at: start.advanced(by: .seconds(delay)), connectionID: 1) {
          throw PhoneReadFailure.session
        }
      }
      #expect(first.input.streamStatus != .closed)
      #expect(!attempt.reopened)
    }
    var partial = PhoneModeExchange()
    try partial.flush { $0.count - 1 }
    #expect(partial.submittedAt == nil)
    #expect(partial.timeout == .notSent)
  }
#endif
