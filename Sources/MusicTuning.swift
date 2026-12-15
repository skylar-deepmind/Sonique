#if os(macOS)
  import Foundation
  import Observation
  import os

  enum MusicScene: String, CaseIterable, Codable {
    case natural, cafe, ceiling, distant

    var title: String {
      switch self {
      case .natural: "自然"
      case .cafe: "咖啡馆"
      case .ceiling: "天花板"
      case .distant: "远景"
      }
    }

    var initial: MusicMix {
      switch self {
      case .natural: MusicMix(scene: self, distance: 60, brightness: 100, level: -22)
      case .cafe: MusicMix(scene: self, distance: 44, brightness: 83, level: -14)
      case .ceiling: MusicMix(scene: self, distance: 70, brightness: 58, level: -20)
      case .distant: MusicMix(scene: self, distance: 92, brightness: 32, level: -26)
      }
    }
  }

  struct MusicMix: Equatable, Codable, Sendable {
    let scene: MusicScene
    var distance: Double
    var brightness: Double
    var level: Double

    var valid: Bool {
      (0...100).contains(distance) && (0...100).contains(brightness) && (-42...0).contains(level)
    }
  }

  @MainActor @Observable final class MusicTuning {
    typealias Control = OSAllocatedUnfairLock<MusicMix>
    private let defaults: UserDefaults?
    private let key = "xm5.tuning.v1"
    private var saved: [MusicScene: MusicMix]
    private(set) var current: MusicMix
    let control: Control

    private struct Preferences: Codable {
      var selected: MusicScene
      var mixes: [MusicMix]
    }

    init(defaults: UserDefaults? = .standard) {
      self.defaults = defaults
      let data = defaults?.data(forKey: key)
      let preferences = data.flatMap { try? JSONDecoder().decode(Preferences.self, from: $0) }
      var values = [MusicScene: MusicMix]()
      for value in preferences?.mixes ?? [] where value.valid { values[value.scene] = value }
      let scene = preferences?.selected ?? .natural
      let initial = values[scene] ?? scene.initial
      saved = values
      current = initial
      control = Control(initialState: initial)
    }

    func select(_ scene: MusicScene) {
      apply(saved[scene] ?? scene.initial)
    }

    func adjust(_ parameter: WritableKeyPath<MusicMix, Double>, to value: Double) {
      var mix = current
      mix[keyPath: parameter] = value.rounded()
      apply(mix)
    }

    func reset() { apply(current.scene.initial) }

    private func apply(_ mix: MusicMix) {
      guard mix.valid, current != mix else { return }
      saved[mix.scene] = mix
      current = mix
      control.withLock { $0 = mix }
      let settings = Preferences(selected: mix.scene, mixes: Array(saved.values))
      if let data = try? JSONEncoder().encode(settings) {
        defaults?.set(data, forKey: key)
      }
    }
  }
#endif
