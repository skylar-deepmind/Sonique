#if os(iOS)
  import AVKit
  import SwiftUI

  // The system owns presentation, available destinations and user choice.
  struct PhoneRoutePicker: UIViewRepresentable {
    var refresh: () -> Void

    func makeUIView(context: Context) -> AVRoutePickerView {
      let picker = AVRoutePickerView()
      picker.delegate = context.coordinator
      picker.prioritizesVideoDevices = false
      picker.tintColor = .white
      picker.activeTintColor = .white
      picker.accessibilityLabel = "选择音频输出"
      return picker
    }

    func updateUIView(_ picker: AVRoutePickerView, context: Context) {
      context.coordinator.refresh = refresh
      picker.isUserInteractionEnabled = context.environment.isEnabled
    }

    func makeCoordinator() -> Coordinator { Coordinator(refresh: refresh) }

    @MainActor final class Coordinator: NSObject, AVRoutePickerViewDelegate {
      var refresh: () -> Void
      init(refresh: @escaping () -> Void) { self.refresh = refresh }

      nonisolated func routePickerViewDidEndPresentingRoutes(_ routePickerView: AVRoutePickerView) {
        Task { @MainActor in self.refresh() }
      }
    }
  }
#endif
