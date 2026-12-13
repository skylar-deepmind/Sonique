import SwiftUI

@main
struct SoniqueApp: App {
  var body: some Scene {
    #if os(macOS)
      Window("Sonique", id: "main") {
        ContentView().frame(minWidth: 330, minHeight: 380)
      }
      .defaultSize(width: 410, height: 660)
      .windowResizability(.contentMinSize)
    #else
      WindowGroup { ContentView() }
    #endif
  }
}

private struct ContentView: View {
  @State private var state = ClipState()
  @Environment(\.scenePhase) private var phase
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    GeometryReader { bounds in
      ScrollView {
        Panel(
          state: state,
          layout: typeSize.isAccessibilitySize || bounds.size.width < 350 ? .list : .grid,
          refresh: refresh, select: { state.selectPreview($0) }
        )
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
      }
      .background(Panel.backdrop.ignoresSafeArea())
      .scrollBounceBehavior(.basedOnSize)
    }
    .task { await SystemAudio.observe(refresh) }
    .onChange(of: phase) { _, new in
      if new == .active { refresh() }
    }
  }

  private func refresh() {
    state.refresh(using: SystemAudio.read)
  }
}
