import SwiftUI

@main
struct SoniqueApp: App {
  #if os(macOS)
    @State private var controller = MacController()
  #endif

  var body: some Scene {
    #if os(macOS)
      Window("Sonique", id: "main") {
        MacPanel(controller: controller, menu: false)
          .frame(minWidth: 330, minHeight: 380)
      }
      .defaultSize(width: 410, height: 700)
      .windowResizability(.contentMinSize)

      MenuBarExtra("Sonique", systemImage: "waveform") {
        MacPanel(controller: controller, menu: true)
          .frame(width: 344)
      }
      .menuBarExtraStyle(.window)
    #else
      WindowGroup { PhonePanel() }
    #endif
  }
}

#if os(macOS)
  private struct MacPanel: View {
    let controller: MacController
    let menu: Bool
    @Environment(\.openWindow) private var openWindow
    @Environment(\.scenePhase) private var phase

    private var outputControls: MacOutputControls {
      MacOutputControls(
        state: controller.state, link: controller.link,
        progress: controller.routeProgress, error: controller.routeError,
        connect: controller.connect, choose: controller.choose)
    }

    var body: some View {
      Group {
        if menu {
          QuickPanel(
            state: controller.state, refresh: controller.refresh, read: controller.read,
            select: controller.select, mac: outputControls,
            showWindow: {
              NSApp.activate()
              openWindow(id: "main")
            }, quit: { NSApp.terminate(nil) })
        } else {
          GeometryReader { bounds in
            ScrollView {
              Panel(
                state: controller.state, layout: bounds.size.width < 350 ? .list : .grid,
                refresh: controller.refresh, select: controller.select, readMode: controller.read,
                mac: outputControls
              )
              .frame(maxWidth: 520).frame(maxWidth: .infinity)
            }.scrollBounceBehavior(.basedOnSize)
          }
        }
      }
      .background(Panel.backdrop.ignoresSafeArea())
      .onAppear { controller.present() }
      .onChange(of: phase) { _, new in if new == .active { controller.present() } }
    }
  }
#else
  private struct PhonePanel: View {
    @State private var state = ClipState()
    @State private var details = PhoneReader()
    @AppStorage("clipShortcutEnabled") private var shortcutEnabled = false
    @State private var handoff = PhoneHandoff()
    @State private var showingSetup = false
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
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
      GeometryReader { bounds in
        ScrollView {
          Panel(
            state: state,
            layout: typeSize.isAccessibilitySize || bounds.size.width < 350 ? .list : .grid,
            refresh: refresh, select: select,
            phoneMode: modeAction,
            connection: Panel.PhoneConnection(
              handoff: handoff, configured: shortcutEnabled, connect: connect,
              configure: { showingSetup = true }),
            phoneStatus: details.status,
            readDetails: {
              refresh()
              details.update(current: state.singleClipOutput, force: true)
            }
          )
          .frame(maxWidth: 520).frame(maxWidth: .infinity)
        }.background(Panel.backdrop.ignoresSafeArea()).scrollBounceBehavior(.basedOnSize)
      }
      .task { await SystemAudio.observe(refresh) }
      .sheet(isPresented: $showingSetup) {
        PhoneConnectionSetup(configured: shortcutEnabled) { enabled in
          shortcutEnabled = enabled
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

    private func connect() {
      guard phase == .active, !showingSetup else { return }
      refresh()
      guard
        let request = handoff.begin(
          enabled: shortcutEnabled, active: phase == .active, output: state,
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
      #else
        state.selectPreview(mode)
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
