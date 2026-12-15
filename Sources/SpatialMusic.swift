#if os(macOS)
  import AVFAudio

  /// A headphone mix for two elevated speakers behind the listener.
  /// One Core Audio callback drives the graph synchronously. It never opens another device.
  final class SpatialMusic {
    private static let capacity = 1024
    private let engine: AVAudioEngine
    private let render: AVAudioEngineManualRenderingBlock
    private let left = Feed()
    private let right = Feed()
    private let stereo: UnsafeMutableAudioBufferListPointer

    // The listener faces -Z. +Y raises the speakers, +Z places them behind the listener.
    // Offset the pair slightly so centered vocals don't reach both ears identically.
    static let leftSpeaker = AVAudio3DPoint(x: -1.65, y: 1.75, z: 1.8)
    static let rightSpeaker = AVAudio3DPoint(x: 1.15, y: 1.85, z: 2.05)

    // Each source owns one preallocated channel. Only the synchronous render block reads it.
    private final class Feed: @unchecked Sendable {
      let samples = UnsafeMutablePointer<Float>.allocate(capacity: SpatialMusic.capacity)
      var position = 0
      var count = 0

      deinit { samples.deallocate() }

      func attach(
        to room: AVAudioEnvironmentNode, in engine: AVAudioEngine,
        format: AVAudioFormat, location: AVAudio3DPoint
      ) {
        let speaker = AVAudioSourceNode(format: format) { [self] _, _, frames, buffers in
          let length = Int(frames)
          guard position + length <= count, buffers.pointee.mNumberBuffers == 1,
            let out = buffers.pointee.mBuffers.mData,
            buffers.pointee.mBuffers.mDataByteSize >= frames * 4
          else {
            return kAudio_ParamError
          }
          out.copyMemory(from: samples + position, byteCount: length * MemoryLayout<Float>.stride)
          position += length
          return noErr
        }
        engine.attach(speaker)
        engine.connect(speaker, to: room, format: format)
        speaker.position = location
        speaker.renderingAlgorithm = .HRTFHQ
        speaker.sourceMode = .pointSource
        speaker.reverbBlend = 0.32
      }
    }

    init(rate: Double) throws {
      guard let mono = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
        let output = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2)
      else { throw XM5Audio.Failure.format }
      let graph = AVAudioEngine()
      try graph.enableManualRenderingMode(
        .realtime, format: output,
        maximumFrameCount: AVAudioFrameCount(Self.capacity))
      let room = AVAudioEnvironmentNode()
      graph.attach(room)
      graph.connect(room, to: graph.mainMixerNode, format: output)
      room.outputType = .headphones
      room.reverbParameters.loadFactoryReverbPreset(.mediumRoom)
      room.reverbParameters.level = -3
      room.reverbParameters.enable = true

      left.attach(to: room, in: graph, format: mono, location: Self.leftSpeaker)
      right.attach(to: room, in: graph, format: mono, location: Self.rightSpeaker)
      graph.prepare()
      try graph.start()
      engine = graph
      render = graph.manualRenderingBlock
      stereo = AudioBufferList.allocate(maximumBuffers: 2)
    }

    deinit {
      engine.stop()
      stereo.unsafeMutablePointer.deallocate()
    }

    private func clean(_ value: Float) -> Float {
      value.isFinite ? max(-1, min(1, value)) : 0
    }

    /// Break large callbacks into bounded pulls. Core Audio owns the caller's interleaved buffers.
    func process(
      _ input: UnsafePointer<Float>, into output: UnsafeMutablePointer<Float>,
      frames: Int
    ) -> Bool {
      var start = 0
      while start < frames {
        let count = min(Self.capacity, frames - start)
        for i in 0..<count {
          let j = (start + i) * 2
          left.samples[i] = clean(input[j])
          right.samples[i] = clean(input[j + 1])
        }
        left.position = 0
        right.position = 0
        left.count = count
        right.count = count

        // Null destinations borrow the engine's planes until the next pull.
        let bytes = UInt32(count * MemoryLayout<Float>.stride)
        for ch in 0..<2 {
          stereo[ch] = AudioBuffer(mNumberChannels: 1, mDataByteSize: bytes, mData: nil)
        }
        guard render(UInt32(count), stereo.unsafeMutablePointer, nil) == .success,
          left.position == count, right.position == count,
          stereo[0].mDataByteSize == bytes, stereo[1].mDataByteSize == bytes,
          let l = stereo[0].mData?.assumingMemoryBound(to: Float.self),
          let r = stereo[1].mData?.assumingMemoryBound(to: Float.self)
        else { return false }
        for i in 0..<count {
          let j = (start + i) * 2
          guard l[i].isFinite, r[i].isFinite else { return false }
          // Preserve interaural level differences even on correlated, full-scale transients.
          let peak = max(abs(l[i]), abs(r[i]))
          let excess = max(0, peak - 0.8)
          let gain: Float = peak > 0.8 ? (0.8 + 0.18 * excess / (0.18 + excess)) / peak : 1
          output[j] = l[i] * gain
          output[j + 1] = r[i] * gain
        }
        start += count
      }
      return true
    }
  }
#endif
