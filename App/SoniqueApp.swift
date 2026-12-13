import SwiftUI

@main
struct SoniqueApp: App {
  var body: some Scene {
    #if os(macOS)
      Window("Sonique", id: "main") {
        ContentView().frame(minWidth: 330, minHeight: 380)
      }
      .defaultSize(width: 410, height: 700)
      .windowResizability(.contentMinSize)
    #else
      WindowGroup { ContentView() }
    #endif
  }
}

private struct ContentView: View {
  @State private var state = ClipState()
  @State private var request: UUID?
  #if os(macOS)
    @State private var lastSample: MacClipReader.Snapshot?
  #endif
  @Environment(\.scenePhase) private var phase
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    GeometryReader { bounds in
      ScrollView {
        Panel(
          state: state,
          layout: typeSize.isAccessibilitySize || bounds.size.width < 350 ? .list : .grid,
          refresh: refresh, select: select, readMode: readMode
        )
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
      }
      .background(Panel.backdrop.ignoresSafeArea())
      .scrollBounceBehavior(.basedOnSize)
    }
    .task { await SystemAudio.observe(refresh) }
    #if os(macOS)
      .task(id: request) {
        guard let id = request else { return }
        let outcome: HeadsetRead
        let target: Mode?
        if case .switching(let mode) = state.headset { target = mode } else { target = nil }
        let prior = lastSample
        lastSample = nil
        do {
          let sample = try await MacClipReader.exchange(changing: target, from: prior)
          guard !Task.isCancelled, id == request else { return }
          lastSample = sample
          outcome =
            sample.reading.firmware == ClipTransaction.supportedFirmware
            ? .result(sample.reading.mode) : .readOnly(sample.reading.mode)
        } catch ClipFailure.permission {
          outcome = .failure("请在「系统设置 → 隐私与安全性 → 蓝牙」允许 Sonique 访问。")
        } catch ClipFailure.ambiguous {
          outcome = .failure("发现多副 Clip，请仅连接一副后重试。")
        } catch ClipFailure.unsupported {
          outcome = .failure("未确认这副耳机支持全部四种音效。")
        } catch {
          outcome = .failure(target == nil ? "读取失败，请检查耳机连接后重试。" : "未能确认切换结果，请重新读取。")
        }
        guard !Task.isCancelled, id == request else { return }
        state.headset = outcome
        request = nil
      }
    #endif
    .onChange(of: phase) { _, new in
      if new == .active { refresh() }
    }
  }

  private func select(_ mode: Mode) {
    #if os(macOS)
      guard request == nil, lastSample != nil, state.headset.canChange else { return }
      state.headset = .switching(mode)
      request = UUID()
    #else
      state.selectPreview(mode)
    #endif
  }

  private var readMode: (() -> Void)? {
    #if os(macOS)
      return {
        guard request == nil else { return }
        state.headset = .loading
        request = UUID()
      }
    #else
      return nil
    #endif
  }

  private func refresh() {
    state.refresh(using: SystemAudio.read)
    if state.headset == .idle {
      request = nil
      #if os(macOS)
        lastSample = nil
      #endif
    }
  }
}
