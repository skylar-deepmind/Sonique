import SwiftUI

@main
struct SoniqueApp: App {
  #if os(macOS)
    @State private var controller = MacController()
  #endif

  var body: some Scene {
    #if os(macOS)
      MenuBarExtra("Sonique", systemImage: "waveform") {
        QuickPanel(
          state: controller.state, links: controller.links, noise: controller.noise,
          volume: controller.volume, backgroundRoom: controller.backgroundRoom,
          progress: controller.routeProgress,
          error: controller.routeError ?? (controller.volumeError ? "无法调节音量，请检查系统声音设置。" : nil),
          refresh: controller.refreshAndRead,
          select: controller.select, selectRoom: controller.selectRoom,
          selectNoise: controller.selectNoise,
          changeVolume: controller.changeVolume, connect: controller.connect,
          choose: controller.choose, disconnect: controller.disconnect,
          quit: { NSApp.terminate(nil) }
        )
        .onAppear { controller.present() }
        .task {
          while !Task.isCancelled {
            do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
            controller.refreshVolume()
          }
        }
      }
      .menuBarExtraStyle(.window)
    #else
      WindowGroup { PhonePanel() }
    #endif
  }
}

#if os(iOS)
  private struct PhonePanel: View {
    @State private var state = ClipState()
    @State private var details = PhoneReader()
    @AppStorage("clipShortcutEnabled") private var shortcutEnabled = false
    @State private var handoff = PhoneHandoff()
    @AppStorage("xm5ShortcutEnabled") private var xm5Enabled = false
    @State private var setup: Headphone?
    @Environment(\.openURL) private var openURL
    #if DEBUG
      private static let modeFirst = ProcessInfo.processInfo.arguments.contains(
        "-SoniqueReadModeOnce")
      @State private var modes = PhoneModeReader(
        readOnLaunch: PhonePanel.modeFirst,
        route: SystemAudio.currentClipID, releaseSession: PhoneModeChannel.release,
        query: PhoneModeChannel.exchange)
    #endif
    @Environment(\.scenePhase) private var phase

    var body: some View {
      Group {
        ScrollView {
          Panel(
            state: state,
            refresh: refresh, select: select,
            phoneMode: modeAction,
            connection: Panel.PhoneConnection(
              handoff: handoff, configured: configured, connect: connect,
              configure: { setup = $0 }),
            phoneStatus: phoneStatus,
            readDetails: {
              refresh()
              details.update(current: state.singleClipOutput, force: true)
              #if DEBUG
                if phase == .active && state.singleClipOutput { modes.read() }
              #endif
            }
          )
          .frame(maxWidth: 520).frame(maxWidth: .infinity)
        }.background(Panel.backdrop.ignoresSafeArea()).scrollBounceBehavior(.basedOnSize)
      }
      // A long-lived listener can capture the initial inactive scene phase.
      // Subscribe with the current view on each activation.
      .task(id: phase) {
        guard phase == .active else { return }
        await SystemAudio.observe {
          guard !Task.isCancelled else { return }
          refresh()
        }
      }
      .sheet(item: $setup) { model in
        PhoneConnectionSetup(model: model, configured: configured(model)) { enabled in
          if model == .clip { shortcutEnabled = enabled } else { xm5Enabled = enabled }
          handoff = PhoneHandoff()
        }
      }
      .onOpenURL { url in
        if handoff.handle(url), phase == .active { refresh() }
      }
      .task(id: handoff.request?.id) {
        guard let request = handoff.request else { return }
        do { try await Task.sleep(until: request.deadline, clock: .continuous) } catch { return }
        guard handoff.request?.id == request.id, phase == .active else { return }
        refresh()
      }
      .onChange(of: phase, initial: startImmediately) { _, new in
        if new == .active { refresh() }
        if new == .background { details.update(current: false) }
        #if DEBUG
          if new == .active { modes.readOnFirstActivation() }
          if new != .active { modes.refresh(active: false) }
        #endif
      }
    }

    private var phoneStatus: PhoneStatus {
      #if DEBUG
        if let ears = modes.ears {
          var info = PhoneInfo()
          if case .information(let data) = details.status { info = data }
          info.ears = ears
          return .information(info)
        }
      #endif
      return details.status
    }

    private func configured(_ model: Headphone) -> Bool {
      model == .clip ? shortcutEnabled : xm5Enabled
    }

    private func connect(_ model: Headphone) {
      guard phase == .active, setup == nil else { return }
      refresh()
      guard
        let request = handoff.begin(
          model: model, enabled: configured(model), active: phase == .active, output: state,
          busy: modeAction?.status.pending == true)
      else { return }
      openURL(request.url) { accepted in
        handoff.opened(request.id, accepted: accepted)
      }
    }

    private func select(_ mode: Mode) {
      #if DEBUG
        guard phase == .active else { return }
        modes.select(mode)
      #endif
    }

    private var startImmediately: Bool {
      #if DEBUG
        Self.modeFirst
      #else
        false
      #endif
    }

    private var modeAction: Panel.PhoneModeAction? {
      #if DEBUG
        (
          modes.status,
          {
            refresh()
            if phase == .active { modes.read() }
          }
        )
      #else
        nil
      #endif
    }

    private func refresh() {
      state.refresh(using: SystemAudio.read)
      if phase == .active { handoff.observe(state) }
      #if DEBUG
        modes.refresh(active: phase == .active && state.singleClipOutput)
        if Self.modeFirst && state.singleClipOutput { return }
      #endif
      details.update(current: phase != .background && state.singleClipOutput)
    }
  }
#endif
