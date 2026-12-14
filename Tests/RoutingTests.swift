#if os(macOS)
  import Testing
  @testable import SoniqueKit

  private let speaker = Output(name: "Speaker", bluetooth: false, current: true, routeID: 1)
  private let clipRoute = Output(name: "WF-LC900", bluetooth: true, current: false, routeID: 2)

  @MainActor private final class RouteFixture {
    var link: ClipLink = .paired
    var routes = [speaker]
    var connections: [ClipLink] = []
    var selections: [UInt32] = []
    var modes: [Mode?] = []
    var onChoose: () throws -> Void = {}
    var onConnect: () throws -> Void = {}

    func controller() -> MacController {
      MacController(
        outputs: { self.routes },
        routing: MacRouting(
          link: { self.link },
          connect: {
            self.connections.append($0)
            try self.onConnect()
          },
          select: {
            self.selections.append($0)
            try self.onChoose()
          }, interval: .zero),
        authorized: { true },
        exchange: { mode, _ in
          self.modes.append(mode)
          return .init(
            reading: .init(firmware: "2.0.3", mode: mode ?? .voice, distance: 1), binding: 1)
        })
    }

    func makeCurrent() {
      link = .connected
      routes = [
        Output(name: clipRoute.name, bluetooth: true, current: true, routeID: 2),
        Output(name: speaker.name, bluetooth: false, current: false, routeID: 1),
      ]
    }
  }

  @Test @MainActor func linkAloneAndLateRouteNeverTakeOver() async {
    let f = RouteFixture()
    f.onConnect = { f.link = .connected }
    let mac = f.controller()
    mac.refresh()
    #expect(f.connections.isEmpty)
    mac.connect()
    mac.connect()
    await mac.waitUntilIdle()
    #expect(f.connections == [.paired])
    #expect(mac.link == .connected)
    #expect(mac.state.detection == .missing)
    f.routes.append(clipRoute)
    mac.refresh()
    mac.read()
    mac.select(.voice)
    await mac.waitUntilIdle()
    #expect(mac.state.detection == .available)
    #expect(mac.state.currentName == speaker.name)
    #expect(f.selections.isEmpty && f.modes.isEmpty)
  }

  @Test @MainActor func accessCheckOrAmbiguityCannotConnect() async {
    let f = RouteFixture()
    f.link = .unchecked
    f.onConnect = { f.link = .paired }
    let mac = f.controller()
    mac.refresh()
    mac.connect()
    await mac.waitUntilIdle()
    for state in [ClipLink.denied, .missing, .connected, .multiple] {
      f.link = state
      mac.refresh()
      mac.connect()
    }
    #expect(f.connections == [.unchecked])
    #expect(f.selections.isEmpty)
  }

  @Test @MainActor func oneExplicitSelectionRequiresActualReadback() async throws {
    let f = RouteFixture()
    f.link = .connected
    f.routes.append(clipRoute)
    let mac = f.controller()
    mac.refresh()
    mac.choose(clipRoute)
    mac.choose(clipRoute)
    #expect(mac.routeProgress != nil)
    #expect(mac.state.currentName == speaker.name)
    await mac.waitUntilIdle()
    #expect(mac.routeError != nil)
    #expect(f.selections == [2])
    #expect(f.modes.isEmpty)
    f.onChoose = { f.makeCurrent() }
    mac.choose(clipRoute)
    mac.select(.leakage)
    await mac.waitUntilIdle()
    #expect(mac.routeError == nil)
    #expect(mac.state.currentName == clipRoute.name)
    #expect(mac.state.headset == .result(.voice))
    #expect(f.modes == [nil])
    let other = try #require(f.routes.last)
    f.onChoose = { f.routes = [speaker, clipRoute] }
    mac.choose(other)
    #expect(mac.state.headset == .idle)
    await mac.waitUntilIdle()
    #expect(mac.state.currentName == speaker.name)
    #expect(f.selections == [2, 2, 1])
    #expect(f.connections.isEmpty && f.modes == [nil])
  }

  @Test @MainActor func staleMissingOrDuplicateTargetsNeverReceiveAWrite() {
    let f = RouteFixture()
    f.routes.append(clipRoute)
    let mac = f.controller()
    mac.refresh()
    f.routes = [speaker]
    mac.choose(clipRoute)
    #expect(mac.routeError != nil)
    var duplicate = clipRoute
    duplicate.routeID = 3
    f.routes = [speaker, clipRoute, duplicate]
    mac.refresh()
    mac.choose(clipRoute)
    duplicate.selectable = false
    f.routes = [speaker, duplicate]
    mac.refresh()
    mac.choose(duplicate)
    mac.choose(speaker)
    #expect(f.selections.isEmpty)
  }

  @Test @MainActor func leavingDuringReadCancelsItButChangingModeLocksRouting() async throws {
    let f = RouteFixture()
    f.makeCurrent()
    let mac = f.controller()
    let other = try #require(f.routes.last)
    f.onChoose = { f.routes = [speaker, clipRoute] }
    mac.refresh()
    #expect(mac.state.headset.pending)
    mac.choose(other)
    await mac.waitUntilIdle()
    #expect(mac.state.headset == .idle)
    f.makeCurrent()
    mac.refresh()
    await mac.waitUntilIdle()
    mac.select(.standard)
    mac.choose(other)
    await mac.waitUntilIdle()
    #expect(mac.state.headset == .result(.standard))
    #expect(f.selections == [1])
    f.link = .paired
    mac.refresh()
    #expect(mac.state.headset == .idle)
  }

  @Test @MainActor func rejectedRouteRequestsStayManual() async {
    let f = RouteFixture()
    f.onConnect = { throw ClipFailure.disconnected }
    f.onChoose = { throw ClipFailure.disconnected }
    let mac = f.controller()
    mac.refresh()
    mac.connect()
    await mac.waitUntilIdle()
    #expect(mac.routeError != nil)
    f.routes.append(clipRoute)
    mac.refresh()
    mac.choose(clipRoute)
    mac.refresh()
    #expect(mac.routeError != nil)
    #expect(mac.routeProgress == nil)
    #expect(mac.state.currentName == speaker.name)
    #expect(f.connections.count == 1 && f.selections == [2])
  }
#endif
