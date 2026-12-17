#if os(macOS) || os(iOS)
  import Foundation
  import Testing
  @testable import SoniqueKit

  @Test func escapedAndFragmentedFrames() throws {
    let frames = [
      MDRFrame(table: 1, sequence: 1, payload: []),
      MDRFrame(table: 12, sequence: 0, payload: [0x3c, 0x3d, 0x3e, 1]),
    ]
    #expect(frames[0].encoded == [0x3e, 1, 1, 0, 0, 0, 0, 2, 0x3c])
    var decoder = MDRFrame.Decoder()
    let decoded = try frames.flatMap(\.encoded).compactMap { try decoder.append($0) }
    #expect(decoded == frames)
    var bad = frames[1].encoded
    bad[bad.count - 2] ^= 1
    #expect(throws: ClipFailure.malformed) {
      for byte in bad { _ = try decoder.append(byte) }
    }
  }

  private func response(_ payload: [UInt8]) -> MDRFrame {
    MDRFrame(table: 12, sequence: 0, payload: payload)
  }

  private func start(_ functions: [UInt8] = [0xe6, 0xeb, 0xe8, 0xe9]) throws -> ClipQuery {
    var query = ClipQuery()
    let replies: [[UInt8]] = [
      [1, 0, 3, 0, 0, 0], [5, 1, 13] + Array("LinkBuds Clip".utf8),
      [5, 2, 5] + Array("2.0.3".utf8),
      [7, 0, UInt8(functions.count)] + functions.flatMap { [$0, 0xff] },
    ]
    for reply in replies {
      #expect(query.reading == nil)
      _ = try query.receive(response(reply))
    }
    return query
  }

  @Test(arguments: Mode.allCases)
  func decodesOnlyCompleteSnapshots(_ mode: Mode) throws {
    var query = try start()
    for (effect, id) in [(Mode.background, UInt8(9)), (.voice, 6), (.leakage, 7)] {
      #expect(query.request.payload == [0xe6, id])
      #expect(query.reading == nil)
      let payload: [UInt8] =
        [0xe7, id, mode == effect ? 0 : 1] + (effect == .background ? [2] : [])
      let next = try query.receive(response(payload))
      #expect(next.first == MDRFrame(table: 1, sequence: 1, payload: []))
    }
    #expect(
      query.reading == ClipReading(firmware: "2.0.3", mode: mode, distance: 2, writable: true))
  }

  @Test func rejectsIncompleteOrInconsistentReads() throws {
    #expect(throws: ClipFailure.unsupported) { _ = try start([0xe6, 0xe8, 0xe9]) }
    var unknown = ClipQuery()
    #expect(throws: ClipFailure.unsupported) {
      _ = try unknown.receive(response([1, 0, 4, 0, 0, 0]))
    }
    var query = try start()
    _ = try query.receive(response([0xe7, 9, 0, 1]))
    #expect(throws: ClipFailure.inconsistent) { _ = try query.receive(response([0xe7, 6, 0])) }
    #expect(throws: ClipFailure.inconsistent) { _ = try query.receive(response([0xe9, 6, 1])) }
    #expect(throws: ClipFailure.malformed) { _ = try query.receive(response([0xe7, 6])) }
    #expect(query.reading == nil)
  }

  @Test func ignoresUnrelatedMessagesAndRejectsWrongModel() throws {
    var query = ClipQuery()
    let initial = query.request
    _ = try query.receive(response([0xa9, 0, 0]))
    #expect(query.request == initial)
    _ = try query.receive(response([1, 0, 3, 0, 0, 0]))
    #expect(throws: ClipFailure.unsupported) {
      _ = try query.receive(response([5, 1, 3, 65, 66, 67]))
    }
    #expect(query.reading == nil)
  }

  @Test func modeReadEmitsOnlyQueriesAndAcknowledgements() throws {
    var query = ClipQuery()
    var outbound = [query.request]
    let replies: [[UInt8]] = [
      [1, 0, 3, 0, 0, 0], [5, 1, 13] + Array("LinkBuds Clip".utf8),
      [5, 2, 5] + Array("2.0.3".utf8), [7, 0, 4, 0xe6, 0, 0xeb, 0, 0xe8, 0, 0xe9, 0],
      [0xe7, 9, 1, 2], [0xe7, 6, 0], [0xe7, 7, 1],
    ]
    for reply in replies {
      outbound += try query.receive(response(reply))
    }
    let requests: [[UInt8]] = [
      [0, 0], [4, 1], [4, 2], [6, 0], [0xe6, 9], [0xe6, 6], [0xe6, 7],
    ]
    let expected = requests.enumerated().flatMap { index, payload in
      [
        MDRFrame(table: 12, sequence: UInt8(index % 2), payload: payload),
        MDRFrame(table: 1, sequence: 1, payload: []),
      ]
    }
    #expect(outbound == expected)
    #expect(query.reading?.mode == .voice)
  }
#endif

#if os(macOS)
  @Test(.enabled(if: ProcessInfo.processInfo.environment["SONIQUE_LIVE_READ"] == "1"))
  @MainActor func readConnectedClip() async throws {
    let reading = try await MacClipReader.read()
    print("Clip mode write capability:", reading.writable)
    #expect(!reading.firmware.isEmpty)
    #expect(reading.distance <= 2)
  }
#endif
