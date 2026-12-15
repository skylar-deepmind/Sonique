#if os(macOS)
  import Foundation

  /// Each input speaker has two ear responses. Files use planar LL, LR, RL, RR Float32.
  struct RoomResponse {
    let planes: [[Float]]

    static func load(rate: Double) throws -> RoomResponse {
      let root = URL.applicationSupportDirectory.appending(path: "Sonique")
      if let measured = read(root: root, rate: rate) { return measured }
      return try simulated(rate: rate)
    }

    static func read(root: URL, rate: Double) -> RoomResponse? {
      let count = Int(rate * 0.625)
      let file = root.appending(path: "cafe-\(Int(rate)).f32")
      let bytes = 4 * count * MemoryLayout<Float>.stride
      guard let handle = try? FileHandle(forReadingFrom: file) else { return nil }
      defer { try? handle.close() }
      guard let data = try? handle.read(upToCount: bytes + 1), data.count == bytes else {
        return nil
      }
      var samples = [Float](repeating: 0, count: count * 4)
      _ = samples.withUnsafeMutableBytes { data.copyBytes(to: $0) }
      guard samples.allSatisfy({ $0.isFinite && abs($0) <= 1 }) else { return nil }
      let planes = stride(from: 0, to: samples.count, by: count).map {
        Array(samples[$0..<($0 + count)])
      }
      guard planes.allSatisfy({ (0.001...1).contains($0.reduce(Float.zero) { $0 + $1 * $1 }) })
      else { return nil }
      for band in MusicRoom.arrivalRanges(rate: rate, length: count) {
        let start = band.lowerBound * MusicRoom.hop
        let end = min(count, band.upperBound * MusicRoom.hop)
        guard planes.contains(where: { $0[start..<end].contains { abs($0) > 0.00001 } }) else {
          return nil
        }
      }
      return RoomResponse(planes: planes)
    }

    /// Use the Mac's own headphone environment when there is no local measurement.
    static func simulated(rate: Double) throws -> RoomResponse {
      let frames = Int(rate * 0.625)
      var planes = [[Float]]()
      for speaker in 0...1 {
        let room = try SpatialMusic(rate: rate)
        var impulse = [Float](repeating: 0, count: frames * 2)
        impulse[speaker] = 1
        var result = [Float](repeating: 0, count: frames * 2)
        guard room.process(impulse, into: &result, frames: frames) else {
          throw XM5Audio.Failure.spatial
        }
        for ear in 0...1 {
          planes.append(stride(from: ear, to: result.count, by: 2).map { result[$0] })
        }
      }
      return RoomResponse(planes: planes)
    }
  }
#endif
