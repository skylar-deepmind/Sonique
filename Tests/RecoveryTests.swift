#if os(macOS)
  import Foundation
  import Testing
  @testable import SoniqueKit

  @MainActor private final class Fixture {
    var outputs = [Output(name: "LinkBuds Clip", bluetooth: true, current: true, routeID: 1)]
    var requests: [Mode?] = []
    var suspended: CheckedContinuation<MacController.Sample, Never>?
    var allowed = true
    func sample(_ mode: Mode) -> MacController.Sample {
      .init(reading: .init(firmware: "2.0.3", mode: mode, distance: 1, writable: true), binding: 1)
    }
    func controller(_ behavior: @escaping @MainActor (Int) async throws -> MacController.Sample)
      -> MacController
    {
      MacController(
        outputs: { self.outputs },
        routing: MacRouting(link: { _ in .connected }, connect: { _, _ in }, select: { _ in }),
        authorized: { self.allowed }, backoff: .zero,
        exchange: {
          mode, _, _ in
          self.requests.append(mode)
          return try await behavior(self.requests.count)
        })
    }
  }

  @Test @MainActor func menuRefreshReadsOnceAndIgnoresSelectedMode() async {
    let fixture = Fixture()
    let session = fixture.controller { _ in fixture.sample(.background) }
    session.refreshAndRead()
    await session.waitUntilIdle()
    session.select(.background)
    session.refreshAndRead()
    await session.waitUntilIdle()
    #expect(fixture.requests == [nil, nil])
    #expect(session.state.headset == .result(.background))
  }

  @Test @MainActor func oneAutomaticReadRetryAndNoWriteReplay() async {
    let fixture = Fixture()
    let session = fixture.controller { count in
      guard count == 2 else { throw ClipFailure.timeout }
      return fixture.sample(.standard)
    }
    session.refresh()
    session.read()
    await session.waitUntilIdle()
    #expect(fixture.requests.count == 2)
    #expect(session.state.headset == .result(.standard))
    session.select(.voice)
    session.select(.background)
    await session.waitUntilIdle()
    #expect(fixture.requests == [nil, nil, .voice])
    #expect(session.state.headset.confirmed == nil)
  }

  @Test @MainActor func lostRouteInvalidatesOutstandingChange() async throws {
    let fixture = Fixture()
    let session = fixture.controller { count in
      if count == 2 { return await withCheckedContinuation { fixture.suspended = $0 } }
      return fixture.sample(.standard)
    }
    session.refresh()
    await session.waitUntilIdle()
    session.select(.voice)
    for _ in 0..<100 where fixture.suspended == nil { await Task.yield() }
    let old = try #require(fixture.suspended)
    let original = fixture.outputs
    fixture.outputs = []
    session.refresh()
    #expect(session.state.headset == .idle)
    #expect(session.state.detection == .missing)
    fixture.outputs = original
    session.refresh()
    await session.waitUntilIdle()
    old.resume(returning: fixture.sample(.voice))
    await Task.yield()
    #expect(fixture.requests == [nil, .voice, nil])
    #expect(session.state.headset == .result(.standard))
  }

  @Test @MainActor func changingOutputIDWithSameNameInvalidatesPriorRead() async {
    let fixture = Fixture()
    let session = fixture.controller { fixture.sample($0 == 1 ? .background : .voice) }
    session.refresh()
    await session.waitUntilIdle()
    fixture.outputs[0].routeID = 9
    session.refresh()
    #expect(!session.state.headset.canChange)
    await session.waitUntilIdle()
    #expect(fixture.requests == [nil, nil])
    #expect(session.state.headset == .result(.voice))
  }

  @Test @MainActor func permissionDeniedNeverTriggersASecondRequest() async {
    let fixture = Fixture()
    fixture.allowed = false
    let session = fixture.controller { _ in throw ClipFailure.permission }
    session.refresh()
    #expect(fixture.requests.isEmpty)
    session.read()
    await session.waitUntilIdle()
    #expect(fixture.requests.count == 1)
    #expect(!session.state.headset.canChange)
  }

  @Test(.enabled(if: ProcessInfo.processInfo.environment["SONIQUE_LIVE_READ"] == "1"))
  @MainActor func repeatedReadOnlyConnections() async throws {
    for _ in 0..<5 {
      let reading = try await MacClipReader.read()
      #expect(!reading.firmware.isEmpty)
    }
  }
#endif
