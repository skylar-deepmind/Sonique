import Testing

@testable import SoniqueKit

private let clip = Output(name: "LinkBuds Clip", bluetooth: true, current: true)
private let xm5 = Output(name: "WH-1000XM5", bluetooth: true, current: true)
private let standby = Output(name: "WF-LC900", bluetooth: true, current: false)

@Test func identifiesTheCurrentClip() {
  #expect(Detection(outputs: [clip]) == .current)
  #expect(Detection(outputs: [standby, clip]) == .current)
  let normalized = Output(name: "  LINKbuds   CLIP ", bluetooth: true, current: true)
  #expect(Detection(outputs: [normalized]) == .current)
}

@Test func distinguishesAnAvailableClip() {
  #expect(Detection(outputs: [xm5, standby]) == .available)
}

@Test func rejectsWrongTransportAndFalseMatches() {
  #expect(Detection(outputs: []) == .missing)
  #expect(Detection(outputs: [xm5]) == .missing)
  #expect(
    Detection(outputs: [Output(name: clip.name, bluetooth: false, current: true)]) == .missing)
  #expect(
    Detection(outputs: [Output(name: "LinkBuds Clip copy", bluetooth: true, current: true)])
      == .missing)
}

@Test func staleResultsAreClearedAndRetryWorks() {
  enum Failure: Error { case unavailable }
  var state = ClipState()
  #expect(state.detection == .checking)
  state.refresh { [clip] }
  #expect(state.detection == .current)
  state.refresh { throw Failure.unavailable }
  #expect(state.detection == .failed)
  state.refresh { [xm5] }
  #expect(state.detection == .missing)
  state.refresh { [clip] }
  #expect(state.detection == .current)
}

@Test func onlyUnambiguousBluetoothModelsAreCurrent() {
  #expect(Mode.allCases.map(\.rawValue) == ["标准", "背景音", "人声增强", "漏音抑制"])
  var state = ClipState()
  state.refresh { [xm5, standby] }
  #expect(state.currentHeadphone == .xm5)
  #expect(state.phoneOutputHint == nil)
  for routes in [
    [xm5, clip], [xm5, xm5], [Output(name: xm5.name, bluetooth: false, current: true)],
    [Output(name: "WF-1000XM5", bluetooth: true, current: true)],
  ] {
    state.refresh { routes }
    #expect(state.currentHeadphone == nil)
  }
}

#if os(macOS)
  @Test func hostInventoryIsReadable() throws {
    let outputs = try SystemAudio.read()
    print("Mac Clip observation: \(Detection(outputs: outputs))")
    #expect(outputs.filter(\.current).count <= 1)
  }
#endif

@Test func aReadExpiresOnRouteChange() {
  var state = ClipState()
  state.refresh { [clip] }
  state.headset = .result(.voice)
  #expect(state.headset == .result(.voice))
  state.refresh { [xm5] }
  #expect(state.headset == .idle)
}

@Test func onlyVerifiedAndWritableSnapshotsEnableChanges() {
  for status in [
    HeadsetRead.idle, .loading, .failure("Unavailable"), .switching(.standard), .readOnly(.voice),
  ] {
    #expect(!status.canChange)
  }
  #expect(HeadsetRead.switching(.voice).confirmed == nil)
  #expect(HeadsetRead.result(.voice).canChange)
  #expect(HeadsetRead.result(.voice).confirmed == .voice)
}

@Test func pickerDismissalAloneDoesNotSelectClip() {
  var state = ClipState()
  let phone = Output(name: "iPhone", bluetooth: false, current: true)
  for _ in 0..<2 {
    state.refresh { [phone] }
    #expect(state.currentName == "iPhone")
    #expect(state.phoneOutputHint != nil)
    #expect(!state.singleClipOutput)
  }
  state.refresh { [clip] }
  #expect(state.singleClipOutput)
  #expect(state.currentName == clip.name)
  #expect(state.phoneOutputHint == nil)
  #expect(state.headset.confirmed == nil)
  state.refresh { [clip, phone] }
  #expect(!state.singleClipOutput)
  #expect(state.phoneOutputHint != nil)
  state.refresh { [] }
  #expect(state.currentName == nil)
  #expect(!state.singleClipOutput)
}
