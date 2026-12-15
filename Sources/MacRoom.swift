#if os(macOS)
  import SwiftUI

  extension BackgroundRoom {
    var name: String {
      switch self {
      case .small: "我的房间"
      case .middle: "客厅"
      case .large: "咖啡厅"
      }
    }

    func stepped(by step: Int) -> Self {
      Self.allCases[min(2, max(0, Int(rawValue) + step))]
    }
  }

  struct RoomDrag {
    let origin: BackgroundRoom
    private(set) var position: CGFloat
    private(set) var choice: BackgroundRoom
    private(set) var cancelled = false
    var showing = false

    init(_ room: BackgroundRoom) {
      origin = room
      position = CGFloat(room.rawValue)
      choice = room
    }

    mutating func move(_ delta: CGSize) {
      guard !cancelled else { return }
      guard abs(delta.height) <= 65 else {
        cancelled = true
        showing = false
        return
      }
      guard showing || abs(delta.width) >= 5 else { return }
      showing = true
      position = min(2, max(0, CGFloat(origin.rawValue) + delta.width / 52))
      // Keep the same detent when the pointer jitters near a boundary.
      if abs(position - CGFloat(choice.rawValue)) > 0.55 {
        choice = BackgroundRoom.allCases[Int(position.rounded())]
      }
    }
  }

  struct MacRoomWaves: View {
    let position: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
      Canvas { context, size in
        let scale = min(size.width / 173, size.height / 30)
        let groups: [[CGFloat]] = [
          [16, 10, 5, 3.6, 3.6], [21, 15, 9, 5, 3.6], [25, 18, 11, 15, 6],
        ]
        for (index, heights) in groups.enumerated() {
          let weight = max(0, 1 - abs(position - CGFloat(index)))
          let center = size.width / 2 + CGFloat(index - 1) * 59 * scale
          let tint =
            scheme == .dark
            ? Color(red: 0.4, green: 0.73, blue: 1) : Color(red: 0.035, green: 0.43, blue: 0.93)
          for offset in -4...4 {
            let x = center + CGFloat(offset) * 5.45 * scale
            let h = heights[abs(offset)] * scale * (0.78 + 0.24 * weight)
            let rect = CGRect(
              x: x - 1.36 * scale, y: (size.height - h) / 2, width: 2.72 * scale, height: h)
            let bar = Path(roundedRect: rect, cornerRadius: 1.36 * scale)
            context.opacity = abs(offset) > index + 2 ? 0.28 : 1
            context.fill(bar, with: .color(Color(red: 0.67, green: 0.75, blue: 0.85)))
            context.fill(bar, with: .color(tint.opacity(weight)))
          }
        }
      }
      .accessibilityHidden(true)
    }
  }
#endif
