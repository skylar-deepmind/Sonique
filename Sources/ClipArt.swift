import SwiftUI

// A stylized open-ear pair built from rounded, shaded SwiftUI shapes.
struct ClipArt: View {
  var body: some View {
    HStack(spacing: 13) {
      bud.rotationEffect(.degrees(-29))
      bud.scaleEffect(x: -1, y: 1).rotationEffect(.degrees(29))
    }
    .shadow(color: Color.indigo.opacity(0.18), radius: 10, y: 11)
    .frame(width: 240, height: 134)
    .accessibilityHidden(true)
  }

  private var bud: some View {
    ZStack {
      let arc = Circle().trim(from: 0.28, to: 0.99)
      arc.stroke(
        Color(red: 0.33, green: 0.29, blue: 0.48), style: .init(lineWidth: 14, lineCap: .round)
      )
      .frame(width: 70, height: 70)
      arc.stroke(
        LinearGradient(
          colors: [.white.opacity(0.72), .clear], startPoint: .topLeading, endPoint: .bottomTrailing
        ),
        style: .init(lineWidth: 11, lineCap: .round)
      ).frame(width: 70, height: 70).offset(y: -1)
      Capsule()
        .fill(
          LinearGradient(
            stops: [
              .init(color: Color(red: 0.48, green: 0.44, blue: 0.64), location: 0),
              .init(color: Color(red: 0.88, green: 0.86, blue: 1), location: 0.24),
              .init(color: Color(red: 0.69, green: 0.65, blue: 0.87), location: 0.56),
              .init(color: Color(red: 0.35, green: 0.32, blue: 0.52), location: 1),
            ], startPoint: .top, endPoint: .bottom)
        )
        .overlay(alignment: .trailing) {
          Circle().fill(.black.opacity(0.55)).frame(width: 3, height: 3).padding(9)
        }
        .frame(width: 65, height: 35)
        .rotationEffect(.degrees(-8)).offset(x: -13, y: 32)
      Circle().fill(
        RadialGradient(
          colors: [
            Color(red: 0.95, green: 0.94, blue: 1), Color(red: 0.73, green: 0.7, blue: 0.91),
            Color(red: 0.38, green: 0.34, blue: 0.55),
          ],
          center: UnitPoint(x: 0.32, y: 0.22), startRadius: 0, endRadius: 36)
      )
      .overlay {
        Capsule().fill(.black.opacity(0.58)).frame(width: 5, height: 12)
          .rotationEffect(.degrees(25)).offset(x: -12, y: 2)
      }
      .frame(width: 41, height: 41).offset(x: 31, y: 1)
    }.frame(width: 102, height: 104)
  }
}
