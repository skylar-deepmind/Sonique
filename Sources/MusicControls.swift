#if os(macOS)
  import SwiftUI

  struct MusicControls: View {
    let tuning: MusicTuning

    var body: some View {
      VStack(spacing: 9) {
        HStack(spacing: 2) {
          ForEach(MusicScene.allCases, id: \.self) { scene in
            let selected = tuning.current.scene == scene
            Button {
              tuning.select(scene)
            } label: {
              Text(scene.title).font(.callout.weight(selected ? .semibold : .regular))
                .frame(maxWidth: .infinity, minHeight: 25)
                .foregroundStyle(selected ? Color.primary : .secondary)
                .background {
                  if selected {
                    RoundedRectangle(cornerRadius: 6)
                      .fill(Color(nsColor: .controlBackgroundColor))
                      .shadow(color: .black.opacity(0.14), radius: 1, y: 0.5)
                  }
                }
            }
            .accessibilityAddTraits(selected ? .isSelected : [])
          }
        }.padding(2).background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
        if tuning.current.scene == .natural {
          adjustment("空间感", \.distance, help: "只调节反射声，拉到最左侧保留原声")
        } else {
          adjustment("距离", \.distance, help: "向右拉远，减弱直达声")
          adjustment("明亮度", \.brightness, help: "向左更柔和，向右更明亮")
        }
        adjustment("音量", \.level, range: -42...0, help: "只调节背景音，不改变系统音量")
        HStack {
          Text(tuning.current.scene == .natural ? "空间感 0% 为原声" : "每个模式单独保存").font(.caption)
            .foregroundStyle(.secondary)
          Spacer()
          Button {
            tuning.reset()
          } label: {
            Label("重置", systemImage: "arrow.counterclockwise")
              .font(.caption.weight(.medium)).padding(.horizontal, 5).frame(height: 20)
              .foregroundStyle(
                tuning.current == tuning.current.scene.initial ? Color.secondary : Color.accentColor
              )
          }
          .help("恢复当前模式的默认设置")
          .accessibilityLabel("重置" + tuning.current.scene.title)
          .disabled(tuning.current == tuning.current.scene.initial)
        }
      }
      .padding(.horizontal, 8).padding(.vertical, 5)
    }

    private func adjustment(
      _ title: String, _ path: WritableKeyPath<MusicMix, Double>,
      range: ClosedRange<Double> = 0...100, help: String
    ) -> some View {
      let value = Binding(
        get: { tuning.current[keyPath: path] }, set: { tuning.adjust(path, to: $0) })
      let text = String(Int(value.wrappedValue)) + (range.upperBound == 0 ? " dB" : "%")
      return HStack(spacing: 6) {
        Text(title).frame(width: 42, alignment: .leading)
        Slider(value: value, in: range)
          .controlSize(.small).tint(.accentColor).labelsHidden()
          .accessibilityLabel(title).accessibilityValue(text)
          .help(help)
        Text(text).monospacedDigit().foregroundStyle(.secondary)
          .frame(width: 48, alignment: .trailing)
      }.font(.callout).frame(minHeight: 20)
    }
  }
#endif
