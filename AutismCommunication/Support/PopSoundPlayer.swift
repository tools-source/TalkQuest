import AVFoundation

/// Synthesizes short, gentle pop sounds in code so no audio assets are needed.
@MainActor
final class PopSoundPlayer {
    private let engine = AVAudioEngine()
    private let players: [AVAudioPlayerNode]
    private let format: AVAudioFormat
    private var nextPlayerIndex = 0

    private static let sampleRate: Double = 44_100

    init() {
        format = AVAudioFormat(standardFormatWithSampleRate: Self.sampleRate, channels: 1)
            ?? AVAudioFormat()
        players = (0..<4).map { _ in AVAudioPlayerNode() }

        for player in players {
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
        }

        engine.mainMixerNode.outputVolume = 0.55
    }

    /// Plays one pop. `pitch` shifts the whole sound up or down (1 is the base bubble pop).
    func playPop(pitch: Double) {
        if engine.isRunning == false {
            try? engine.start()
        }
        guard engine.isRunning else { return }

        let detunedFrequency = 560 * pitch * Double.random(in: 0.94...1.06)
        guard let buffer = Self.makePopBuffer(format: format, baseFrequency: detunedFrequency) else { return }

        let player = players[nextPlayerIndex]
        nextPlayerIndex = (nextPlayerIndex + 1) % players.count

        player.stop()
        player.scheduleBuffer(buffer)
        player.play()
    }

    func stop() {
        for player in players where player.isPlaying {
            player.stop()
        }
        engine.stop()
    }

    private static func makePopBuffer(format: AVAudioFormat, baseFrequency: Double) -> AVAudioPCMBuffer? {
        let duration = 0.16
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else {
            return nil
        }

        var phase: Double = 0

        for frame in 0..<Int(frameCount) {
            let time = Double(frame) / sampleRate

            // A water-drop pop: a soft click, then a quick upward chirp that fades out.
            let frequency = baseFrequency * (1 + 0.9 * (1 - exp(-time * 30)))
            phase += 2 * .pi * frequency / sampleRate

            let attack = min(1, time / 0.004)
            let release = min(1, (duration - time) / 0.02)
            let envelope = exp(-time * 26) * attack * release
            let click = exp(-time * 340) * 0.3 * Double.random(in: -1...1)

            channel[frame] = Float((sin(phase) * 0.85 + click) * envelope * 0.5)
        }

        buffer.frameLength = frameCount
        return buffer
    }
}
