#if os(macOS)
  import CoreAudio
  import Testing
  @testable import SoniqueKit

  private let speaker = Output(name: "Speaker", bluetooth: false, current: true, routeID: 1)
  private let clipRoute = Output(name: "WF-LC900", bluetooth: true, current: false, routeID: 2)

  @MainActor private final class RouteFixture {
    var link: ClipLink = .paired
    var linkReads = 0
    var routes = [speaker]
    var connections: [ClipLink] = []
    var disconnections: [Output] = []
    var onDisconnect: () throws -> Void = {}
    var selections: [UInt32] = []
    var modes: [Mode?] = []
    var onChoose: () throws -> Void = {}
    var onConnect: () throws -> Void = {}

    func controller() -> MacController {
      MacController(
        volumeControl: VolumeControl(
          read: { _ in .init(level: 0.25, muted: false) },
          write: { _, _ in Issue.record("Unexpected volume write") }),
        noiseExchange: { target, _ in
          #expect(target == nil)
          return .init(
            reading: .init(
              firmware: "2.5.1", mode: .ambient, ambientSelected: true,
              focus: 0, level: 12), binding: 8)
        },
        outputs: { self.routes },
        routing: MacRouting(
          link: { model in
            if model == .clip { self.linkReads += 1 }
            return self.link
          },
          connect: {
            self.connections.append($1)
            try self.onConnect()
          },
          select: {
            self.selections.append($0)
            try self.onChoose()
          },
          disconnect: { output in
            self.disconnections.append(output)
            try self.onDisconnect()
          }, interval: .zero),
        authorized: { true },
        exchange: { mode, _, room in
          self.modes.append(mode)
          return .init(
            reading: .init(
              firmware: "3.0.0", mode: mode ?? .voice, distance: room?.rawValue ?? 1, writable: true
            ),
            binding: 1)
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

  @Test @MainActor func roomChangesRequireCurrentClipAndSkipDuplicates() async {
    let fixture = RouteFixture()
    fixture.makeCurrent()
    let mac = fixture.controller()
    mac.refresh()
    #expect(mac.backgroundRoom == nil)
    await mac.waitUntilIdle()
    #expect(mac.backgroundRoom == .middle)
    mac.selectRoom(.large)
    mac.selectRoom(.small)
    #expect(mac.backgroundRoom == nil)
    await mac.waitUntilIdle()
    #expect(mac.backgroundRoom == .large)
    mac.selectRoom(.large)
    mac.selectRoom(.small)
    await mac.waitUntilIdle()
    #expect(mac.backgroundRoom == .small)
    fixture.routes = [speaker]
    mac.selectRoom(.middle)
    await mac.waitUntilIdle()
    #expect(mac.backgroundRoom == nil)
    #expect(fixture.modes == [nil, .background, .background])
  }

  @Test func roomDragFollowsPointerWithoutJitterAndCancelsVertically() {
    var drag = RoomDrag(.middle)
    drag.move(CGSize(width: 4, height: 0))
    #expect(!drag.showing)
    drag.move(CGSize(width: 31, height: 2))
    #expect(drag.showing && drag.choice == .large)
    drag.move(CGSize(width: 25, height: 1))
    #expect(drag.choice == .large)
    drag.move(CGSize(width: -150, height: 0))
    #expect(drag.choice == .small && drag.position == 0)
    drag.move(CGSize(width: 50, height: 70))
    drag.move(CGSize(width: 50, height: 0))
    #expect(drag.cancelled && !drag.showing)
    #expect(BackgroundRoom.large.stepped(by: 1) == .large)
    #expect(BackgroundRoom.small.stepped(by: -1) == .small)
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

  @Test @MainActor func delayedLinkAfterTimeoutReadsOnceWithoutReconnecting() async throws {
    let f = RouteFixture()
    f.onConnect = { throw ClipFailure.disconnected }
    let mac = f.controller()
    mac.refresh()
    mac.connect()
    await mac.waitUntilIdle()
    #expect(mac.routeError != nil)
    f.makeCurrent()
    f.link = .paired
    mac.refresh()
    #expect(!mac.state.action(for: .clip, link: mac.link).enabled)
    #expect(f.modes.isEmpty)
    f.link = .connected
    await mac.waitUntilIdle()
    let clip = try #require(mac.state.currentOutput)
    #expect(mac.state.action(for: .clip, link: mac.link) == .disconnect(clip))
    #expect(mac.state.headset == .result(.voice))
    #expect(mac.routeError == nil)
    #expect(f.modes == [nil])
    #expect(f.connections == [.paired] && f.selections.isEmpty && f.disconnections.isEmpty)
  }

  @Test @MainActor func delayedLinkNeverFollowsALostOrAmbiguousRoute() async {
    for link in [ClipLink.paired, .denied, .multiple, .missing] {
      let f = RouteFixture()
      let mac = f.controller()
      f.makeCurrent()
      f.link = .paired
      mac.refresh()
      f.link = link
      if link == .paired { f.routes = [speaker, clipRoute] }
      await mac.waitUntilIdle()
      #expect(mac.state.headset == .idle && f.modes.isEmpty)
      #expect(f.connections.isEmpty && f.disconnections.isEmpty && f.selections.isEmpty)
      #expect(mac.link == link)
      if link == .paired { #expect(mac.state.currentOutput == speaker) }
    }
  }

  @Test @MainActor func pairedRouteStopsCheckingUntilAnotherEvent() async {
    let f = RouteFixture()
    f.makeCurrent()
    f.link = .paired
    let mac = f.controller()
    mac.refresh()
    await mac.waitUntilIdle()
    #expect(f.linkReads == 11)
    #expect(mac.state.headset == .idle && f.modes.isEmpty)
    #expect(f.connections.isEmpty && f.selections.isEmpty && f.disconnections.isEmpty)
    f.link = .connected
    mac.refresh()
    mac.refresh()
    await mac.waitUntilIdle()
    #expect(f.modes == [nil] && mac.state.headset == .result(.voice))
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

  @Test @MainActor func modelSpecificRequestsAndModeInvalidation() async {
    let xm5 = Output(name: "WH-1000XM5", bluetooth: true, current: true, routeID: 3)
    var routes = [speaker]
    var connections: [Headphone] = []
    var changes: [NoiseMode?] = []
    var link = ClipLink.paired
    let mac = MacController(
      noiseExchange: { target, previous in
        changes.append(target)
        if target != nil { #expect(previous?.binding == 9) }
        return .init(
          reading: .init(
            firmware: "3.0.0", mode: target ?? .ambient,
            ambientSelected: target == nil, focus: 0, level: 12), binding: 9)
      },
      outputs: { routes },
      routing: MacRouting(
        link: { $0 == .xm5 ? link : .missing },
        connect: { model, _ in
          connections.append(model)
          routes = [xm5]
          link = .connected
        }, select: { _ in Issue.record("Unexpected output change") }, interval: .zero),
      authorized: { true },
      exchange: { _, _, _ in
        Issue.record("Unexpected Clip command")
        throw ClipFailure.unsupported
      })
    mac.refresh()
    mac.connect(.clip)
    mac.connect(.xm5)
    mac.connect(.xm5)
    await mac.waitUntilIdle()
    #expect(connections == [.xm5])
    #expect(mac.noise == .result(.ambient))
    mac.select(.voice)
    mac.selectNoise(.ambient)
    mac.selectNoise(.cancelling)
    mac.selectNoise(.off)
    await mac.waitUntilIdle()
    #expect(changes == [nil, .cancelling])
    #expect(mac.noise == .result(.cancelling))
    routes = [speaker]
    mac.selectNoise(.off)
    #expect(mac.noise == .idle && mac.state.headset == .idle)
    #expect(changes == [nil, .cancelling])
  }

  @Test @MainActor func volumeFollowsOnlyTheObservedOutput() {
    var routes = [speaker]
    var levels = [UInt32(1): 0.12, 2: 0.25]
    var writes: [UInt32] = []
    let mac = MacController(
      volumeControl: VolumeControl(
        read: { id in .init(level: levels[id] ?? 0, muted: false) },
        write: { id, action in
          writes.append(id)
          guard case .level(let new) = action else { throw ClipFailure.disconnected }
          levels[id] = new
        }), outputs: { routes },
      routing: MacRouting(link: { _ in .connected }, connect: { _, _ in }, select: { _ in }),
      authorized: { false })
    mac.refresh()
    #expect(mac.volume?.level == 0.12)
    levels[1] = 0.4
    mac.refreshVolume()
    #expect(mac.volume?.level == 0.4)
    mac.changeVolume(speaker, .level(.nan))
    mac.changeVolume(speaker, .level(1.1))
    mac.changeVolume(speaker, .level(0.2))
    #expect(mac.volume?.level == 0.2)
    let clip = Output(name: "LinkBuds Clip", bluetooth: true, current: true, routeID: 2)
    routes = [clip]
    mac.changeVolume(speaker, .level(0.9))
    #expect(writes == [1] && mac.volume?.level == 0.25)
    mac.changeVolume(clip, .mute(true))
    #expect(mac.volumeError && mac.volume?.muted == false)
    mac.changeVolume(clip, .level(0.18))
    #expect(!mac.volumeError && mac.volume?.level == 0.18)
    routes = []
    mac.refresh()
    #expect(mac.volume == nil && writes == [1, 2, 2])
  }

  @Test func outputIconsFollowTransportWithoutGrantingHeadsetControl() {
    let wired = OutputKind(
      transport: kAudioDeviceTransportTypeBuiltIn,
      terminal: kAudioStreamTerminalTypeHeadphones, name: "Jack")
    let builtIn = OutputKind(
      transport: kAudioDeviceTransportTypeBuiltIn,
      terminal: kAudioStreamTerminalTypeSpeaker, name: "Mac mini Speakers")
    let screen = OutputKind(
      transport: kAudioDeviceTransportTypeHDMI, terminal: nil, name: "Display")
    #expect(wired == .wired && builtIn == .builtIn && screen == .display)
    #expect(
      OutputKind(
        transport: kAudioDeviceTransportTypeBuiltIn, terminal: nil,
        name: "External Headphones") == .wired)
    let jack = Output(name: "WH-1000XM5", bluetooth: false, current: false, routeID: 4, kind: wired)
    #expect(jack.headphone == nil)
    #expect(jack.symbol == wired.symbol)
  }

  @Test func outputButtonsMergeAvailableAndPairedModelsOnlyOnce() {
    var state = ClipState()
    var system = speaker
    system.kind = .builtIn
    let display = Output(
      name: "Screen", bluetooth: false, current: false, routeID: 3, kind: .display)
    let jack = Output(name: "Jack", bluetooth: false, current: false, routeID: 4, kind: .wired)
    let hidden = Output(
      name: "Helper", bluetooth: false, current: false, routeID: 5, selectable: false,
      kind: .virtual)
    let extras = [system, jack, display]
    state.refresh { [display, hidden, system, jack] }
    #expect(state.otherOutputs == extras)
    for model in Headphone.allCases {
      #expect(!state.action(for: model, link: .denied).enabled)
      #expect(state.action(for: model, link: .paired) == .connect)
    }
    state.refresh { [display, hidden, system, jack, clipRoute] }
    #expect(state.otherOutputs == extras)
    #expect(state.action(for: .clip, link: .paired) == .choose(clipRoute))
    #expect(state.action(for: .xm5, link: .paired) == .connect)
    state.refresh { throw ClipFailure.disconnected }
    #expect(state.otherOutputs.isEmpty)
    #expect(!state.action(for: .clip, link: .paired).enabled)
  }

  @Test @MainActor func connectAndSelectOnlyDuringTheExplicitRequest() async {
    let f = RouteFixture()
    f.onConnect = {
      f.link = .connected
      f.routes.append(clipRoute)
    }
    f.onChoose = { f.makeCurrent() }
    let mac = f.controller()
    mac.refresh()
    mac.connect()
    #expect(mac.routeProgress == .connecting(.clip))
    await mac.waitUntilIdle()
    #expect(f.selections == [2])
    #expect(mac.state.currentHeadphone == .clip)
    #expect(mac.state.headset.confirmed == .voice)
    f.link = .paired
    f.routes = [speaker]
    f.onConnect = {
      f.link = .connected
      f.routes = [Output(name: "Other", bluetooth: false, current: true, routeID: 7), clipRoute]
    }
    mac.refresh()
    mac.connect()
    await mac.waitUntilIdle()
    #expect(f.selections == [2])
    #expect(mac.state.currentOutput?.routeID == 7)
  }

  @Test @MainActor func disconnectOnlyCurrentHeadsetAndRestoreAvailableOutput() async throws {
    let f = RouteFixture()
    let mac = f.controller()
    mac.refresh()
    mac.disconnect(speaker)
    f.makeCurrent()
    mac.refresh()
    await mac.waitUntilIdle()
    let clip = try #require(mac.state.currentOutput)
    #expect(mac.state.action(for: .clip, link: .connected) == .disconnect(clip))
    f.onDisconnect = {
      f.link = .paired
      f.routes = [
        speaker.inactive, Output(name: "Screen", bluetooth: false, current: true, routeID: 3),
      ]
    }
    f.onChoose = { f.routes = [speaker] }
    mac.disconnect(clip)
    mac.disconnect(clip)
    #expect(mac.routeProgress == .disconnecting(.clip))
    await mac.waitUntilIdle()
    #expect(f.disconnections == [clip] && f.selections == [1])
    #expect(mac.state.currentOutput == speaker && mac.routeError == nil)
    #expect(mac.state.headset == .idle)
  }

  @Test @MainActor func disconnectRechecksRouteAndRequiresObservedRemoval() async {
    let f = RouteFixture()
    let xm = Output(name: "WH-1000XM5", bluetooth: true, current: true, routeID: 8)
    f.link = .connected
    f.routes = [xm]
    let mac = f.controller()
    mac.refresh()
    #expect(mac.state.action(for: .xm5, link: .connected) == .disconnect(xm))
    #expect(!mac.state.action(for: .xm5, link: .multiple).enabled)
    mac.disconnect(xm)
    f.routes = [speaker, xm.inactive]
    await mac.waitUntilIdle()
    #expect(f.disconnections.isEmpty)
    f.routes = [xm]
    mac.refresh()
    mac.disconnect(xm)
    await mac.waitUntilIdle()
    #expect(mac.routeError != nil && mac.state.currentOutput == xm)
    #expect(f.disconnections == [xm] && f.selections.isEmpty)
    f.onDisconnect = {
      f.link = .paired
      f.routes = [speaker]
    }
    mac.disconnect(xm)
    await mac.waitUntilIdle()
    #expect(mac.state.currentOutput == speaker && mac.routeError == nil)
    #expect(f.disconnections == [xm, xm] && f.selections.isEmpty)
  }

  @Test @MainActor func disconnectNeverTargetsDuplicatesOrReusesAReplacedFallback() async throws {
    let f = RouteFixture()
    let mac = f.controller()
    mac.refresh()
    f.makeCurrent()
    let clip = try #require(f.routes.first)
    f.routes.append(Output(name: "LinkBuds Clip", bluetooth: true, current: false, routeID: 88))
    mac.refresh()
    #expect(!mac.state.action(for: .clip, link: .connected).enabled)
    mac.disconnect(clip)
    #expect(mac.routeProgress == nil)
    f.makeCurrent()
    mac.refresh()
    await mac.waitUntilIdle()
    mac.select(.leakage)
    mac.disconnect(clip)
    await mac.waitUntilIdle()
    #expect(f.disconnections.isEmpty)
    f.onDisconnect = {
      f.link = .paired
      f.routes = [
        Output(name: "Other", bluetooth: false, current: false, routeID: 1),
        Output(name: "Screen", bluetooth: false, current: true, routeID: 9),
      ]
    }
    mac.disconnect(clip)
    await mac.waitUntilIdle()
    #expect(f.disconnections == [clip])
    #expect(f.selections.isEmpty && mac.state.currentOutput?.routeID == 9)
  }

  @Test @MainActor func switchOrdinaryOutputsWithoutEitherHeadset() async {
    let f = RouteFixture()
    f.link = .missing
    let display = Output(
      name: "Screen", bluetooth: false, current: false, routeID: 3, kind: .display)
    f.routes = [speaker, display]
    let mac = f.controller()
    mac.refresh()
    f.onChoose = {
      f.routes = [
        Output(name: display.name, bluetooth: false, current: true, routeID: 3, kind: .display)
      ]
    }
    mac.choose(display)
    await mac.waitUntilIdle()
    #expect(mac.state.currentOutput?.kind == .display && mac.routeError == nil)
    #expect(f.selections == [3] && f.connections.isEmpty && f.modes.isEmpty)
    #expect(mac.state.headset == .idle && mac.noise == .idle)
  }
#endif
