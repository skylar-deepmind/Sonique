import Foundation
import Testing

@testable import SoniqueKit

struct PhoneHandoffTests {
  let phone = Output(name: "iPhone", bluetooth: false, current: true)
  let clip = Output(name: "LinkBuds Clip", bluetooth: true, current: true)

  private func route(_ outputs: Output...) -> ClipState {
    var state = ClipState()
    state.refresh { outputs }
    return state
  }

  @Test func requiresDeliberateIdleRequest() throws {
    var state = PhoneHandoff()
    let other = route(phone)
    var failed = ClipState()
    failed.refresh { throw CocoaError(.fileReadUnknown) }
    for blocked in [ClipState(), failed, route(clip), route(clip, phone)] {
      #expect(state.begin(enabled: true, active: true, output: blocked, busy: false) == nil)
    }
    #expect(state.begin(enabled: false, active: true, output: other, busy: false) == nil)
    #expect(state.begin(enabled: true, active: false, output: other, busy: false) == nil)
    #expect(state.begin(enabled: true, active: true, output: other, busy: true) == nil)
    let available = Output(name: clip.name, bluetooth: true, current: false)
    let firstRequest = state.begin(
      enabled: true, active: true, output: route(phone, available), busy: false)
    let first = try #require(firstRequest)
    #expect(state.begin(enabled: true, active: true, output: other, busy: false) == nil)
    let url = try #require(URLComponents(url: first.url, resolvingAgainstBaseURL: false))
    #expect(url.scheme == "shortcuts" && url.host == "x-callback-url")
    #expect(url.path == "/run-shortcut")
    let items = try #require(url.queryItems)
    #expect(items.count == 4)
    #expect(items.first == URLQueryItem(name: "name", value: "Sonique Clip"))
    for outcome in PhoneHandoff.Outcome.allCases {
      #expect(
        items.contains(
          URLQueryItem(name: "x-" + outcome.rawValue, value: first.callback(outcome).absoluteString)
        ))
    }
  }

  @Test func callbackCannotConfirmAudioOrMode() throws {
    var state = PhoneHandoff()
    let other = route(phone)
    let firstRequest = state.begin(enabled: true, active: true, output: other, busy: false)
    let first = try #require(firstRequest)
    state.opened(first.id, accepted: true)
    let foreign = state.handle(URL(string: "sonique-clip://handoff/other/success")!)
    #expect(!foreign)
    let extra = state.handle(first.callback(.success).appendingPathComponent("error"))
    #expect(!extra)
    let returned = state.handle(
      first.callback(.success).appending(queryItems: [
        .init(name: "result", value: "LinkBuds Clip")
      ]))
    #expect(returned)
    let duplicate = state.handle(first.callback(.cancel))
    #expect(!duplicate)
    state.opened(first.id, accepted: false)
    state.observe(other)
    state.observe(route(clip, phone))
    #expect(state.request == first)
    state.observe(other, now: first.deadline)
    #expect(state.failure == .unconfirmed && state.request == nil)
    let current = route(clip)
    state.observe(current)
    #expect(state == PhoneHandoff())
    #expect(current.headset.confirmed == nil)
  }

  @Test func callbacksExpireAndCannotReplay() throws {
    var state = PhoneHandoff()
    let other = route(phone)
    let firstRequest = state.begin(enabled: true, active: true, output: other, busy: false)
    let first = try #require(firstRequest)
    let expired = state.handle(first.callback(.error), now: first.deadline)
    #expect(!expired)
    state.observe(other, now: first.deadline)
    let secondRequest = state.begin(enabled: true, active: true, output: other, busy: false)
    let second = try #require(secondRequest)
    state.opened(first.id, accepted: false)
    let replay = state.handle(first.callback(.error))
    #expect(!replay)
    #expect(state.request == second && state.failure == nil)
    state.observe(route(clip))
    let late = state.handle(second.callback(.error))
    #expect(!late)
    #expect(state == PhoneHandoff())
  }

  @Test func failedLaunchAndUnsuccessfulReturns() throws {
    var state = PhoneHandoff()
    let other = route(phone)
    let firstRequest = state.begin(enabled: true, active: true, output: other, busy: false)
    let first = try #require(firstRequest)
    state.opened(first.id, accepted: false)
    #expect(state.failure == .unavailable && state.request == nil)
    for outcome in [PhoneHandoff.Outcome.cancel, .error] {
      let nextRequest = state.begin(enabled: true, active: true, output: other, busy: false)
      let next = try #require(nextRequest)
      let handled = state.handle(next.callback(outcome))
      #expect(handled)
      #expect(state.failure == (outcome == .cancel ? .cancelled : .shortcut))
      #expect(state.request == nil)
    }
  }

  @Test func independentXM5ShortcutRequiresItsOwnRoute() throws {
    let xm5 = Output(name: "WH-1000XM5", bluetooth: true, current: true)
    var state = PhoneHandoff()
    let attempt = state.begin(
      model: .xm5, enabled: true, active: true, output: route(clip), busy: false)
    let request = try #require(attempt)
    #expect(request.url.absoluteString.contains("name=Sonique%20XM5"))
    let accepted = state.handle(request.callback(.success))
    #expect(accepted)
    state.observe(route(clip))
    state.observe(route(xm5, phone))
    #expect(state.request == request)
    state.observe(route(xm5))
    #expect(state == PhoneHandoff())
    #expect(
      state.begin(model: .xm5, enabled: true, active: true, output: route(xm5), busy: false) == nil)
    #expect(
      state.begin(model: .clip, enabled: true, active: true, output: route(xm5), busy: false) != nil
    )
  }

  @Test func quickReturnAfterConfirmedTransferDoesNotFailAtDeadline() throws {
    let xm5 = Output(name: "WH-1000XM5", bluetooth: true, current: true)
    for (from, to) in [(clip, xm5), (xm5, clip)] {
      var state = PhoneHandoff()
      let target = try #require(to.headphone)
      let attempt = state.begin(
        model: target, enabled: true, active: true, output: route(from), busy: false)
      let request = try #require(attempt)
      state.observe(route(to))
      #expect(state.request == nil)
      state.observe(route(from), now: request.deadline)
      #expect(state.failure == nil)
    }
  }
}
