import AVFoundation
import Observation
import UIKit

@MainActor
@Observable
final class SpeechService {
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private var audioPlayer: AVAudioPlayer?
    @ObservationIgnored private var playbackTask: Task<Void, Never>?

    var playingCardID: String?

    func speak(_ text: String) {
        let trimmedText = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedText.isEmpty == false else { return }

        stopRecordingPlayback()
        synthesizer.stopSpeaking(at: .immediate)

        let utterance = AVSpeechUtterance(string: trimmedText)
        utterance.rate = 0.44
        utterance.pitchMultiplier = 1.05
        utterance.volume = 1.0
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        synthesizer.speak(utterance)
    }

    func playRecording(_ data: Data, for cardID: String) {
        synthesizer.stopSpeaking(at: .immediate)
        stopRecordingPlayback()

        do {
            audioPlayer = try AVAudioPlayer(data: data)
            audioPlayer?.prepareToPlay()
            audioPlayer?.play()
            playingCardID = cardID

            let duration = audioPlayer?.duration ?? 0
            playbackTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(Int(duration * 1000) + 200))
                await MainActor.run {
                    guard self?.playingCardID == cardID else { return }
                    self?.stopRecordingPlayback()
                }
            }
        } catch {
            playingCardID = nil
        }
    }

    func playMatchPrompt(promptAudioData: Data?, target: CommunicationCard) async {
        synthesizer.stopSpeaking(at: .immediate)
        stopRecordingPlayback()

        if let promptAudioData {
            await playRecordingChunk(promptAudioData, cardID: "match-prompt")
        } else {
            await speakChunk("Find")
        }

        guard Task.isCancelled == false else { return }

        await playCardChunk(target)

        await MainActor.run {
            guard Task.isCancelled == false else { return }
            self.stopRecordingPlayback()
        }
    }

    func playCardAndWait(_ card: CommunicationCard) async {
        synthesizer.stopSpeaking(at: .immediate)
        stopRecordingPlayback()

        await playCardChunk(card)

        await MainActor.run {
            guard Task.isCancelled == false else { return }
            self.stopRecordingPlayback()
        }
    }

    func stopRecordingPlayback() {
        playbackTask?.cancel()
        playbackTask = nil
        synthesizer.stopSpeaking(at: .immediate)
        audioPlayer?.stop()
        audioPlayer = nil
        playingCardID = nil
    }

    func tapFeedback(enabled: Bool) {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }

    private func playRecordingChunk(_ data: Data, cardID: String) async {
        await MainActor.run {
            do {
                audioPlayer = try AVAudioPlayer(data: data)
                audioPlayer?.prepareToPlay()
                audioPlayer?.play()
                playingCardID = cardID
            } catch {
                playingCardID = nil
            }
        }

        let duration = await MainActor.run { audioPlayer?.duration ?? 0 }
        try? await Task.sleep(for: .milliseconds(Int(duration * 1000) + 180))
    }

    private func playCardChunk(_ card: CommunicationCard) async {
        if let audioData = card.audioData {
            await playRecordingChunk(audioData, cardID: card.id)
        } else {
            let spokenText = card.phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? card.title : card.phrase
            await speakChunk(spokenText)
        }
    }

    private func speakChunk(_ text: String) async {
        await MainActor.run {
            let utterance = AVSpeechUtterance(string: text)
            utterance.rate = 0.44
            utterance.pitchMultiplier = 1.05
            utterance.volume = 1.0
            utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
            playingCardID = "sentence-tts"
            synthesizer.speak(utterance)
        }

        let estimatedDuration = max(0.8, Double(text.count) * 0.055)
        try? await Task.sleep(for: .milliseconds(Int(estimatedDuration * 1000)))
    }
}

@MainActor
@Observable
final class AudioRecorder {
    var isRecording = false
    var lastRecordingData: Data?
    var errorMessage: String?

    @ObservationIgnored private var audioEngine: AVAudioEngine?
    @ObservationIgnored private var recordingFile: AVAudioFile?
    @ObservationIgnored private var recordingURL: URL?
    @ObservationIgnored private var previewPlayer: AVAudioPlayer?

    func startRecording() {
        errorMessage = nil

        AVAudioApplication.requestRecordPermission { [weak self] granted in
            Task { @MainActor in
                guard let self else { return }

                guard granted else {
                    self.errorMessage = "Microphone access is required to record audio."
                    self.isRecording = false
                    return
                }

                do {
                    let session = AVAudioSession.sharedInstance()
                    try session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetooth])
                    try session.setActive(true)

                    let engine = AVAudioEngine()
                    let inputNode = engine.inputNode
                    try inputNode.setVoiceProcessingEnabled(true)

                    let format = inputNode.outputFormat(forBus: 0)
                    let url = FileManager.default.temporaryDirectory.appendingPathComponent("talk-card-\(UUID().uuidString).caf")
                    let file = try AVAudioFile(forWriting: url, settings: format.settings)

                    inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                        try? file.write(from: buffer)
                    }

                    engine.prepare()
                    try engine.start()

                    self.audioEngine = engine
                    self.recordingFile = file
                    self.recordingURL = url
                    self.isRecording = true
                } catch {
                    self.errorMessage = "Could not start recording."
                    self.stopRecording()
                    self.isRecording = false
                }
            }
        }
    }

    func stopRecording() {
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil
        recordingFile = nil
        isRecording = false

        if let url = recordingURL {
            lastRecordingData = (try? cleanedRecordingData(from: url)) ?? (try? Data(contentsOf: url))
        }
    }

    func clearRecording() {
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil
        recordingFile = nil
        recordingURL = nil
        previewPlayer?.stop()
        isRecording = false
        lastRecordingData = nil
    }

    func play(data: Data?) {
        guard let data else { return }

        do {
            previewPlayer = try AVAudioPlayer(data: data)
            previewPlayer?.play()
        } catch {
            errorMessage = "Could not play the recording."
        }
    }

    private func cleanedRecordingData(from url: URL) throws -> Data {
        let sourceFile = try AVAudioFile(forReading: url)
        let frameCount = AVAudioFrameCount(sourceFile.length)
        guard frameCount > 0,
              let sourceBuffer = AVAudioPCMBuffer(pcmFormat: sourceFile.processingFormat, frameCapacity: frameCount) else {
            return try Data(contentsOf: url)
        }

        try sourceFile.read(into: sourceBuffer)

        guard let sourceChannels = sourceBuffer.floatChannelData else {
            return try Data(contentsOf: url)
        }

        let frameLength = Int(sourceBuffer.frameLength)
        guard frameLength > 0 else {
            return try Data(contentsOf: url)
        }

        let sampleRate = sourceBuffer.format.sampleRate
        let windowSize = max(128, Int(sampleRate * 0.02))
        let windowLevels = rmsLevels(for: sourceChannels, channelCount: Int(sourceBuffer.format.channelCount), frameLength: frameLength, windowSize: windowSize)
        guard let activeRange = activeFrameRange(from: windowLevels, frameLength: frameLength, windowSize: windowSize, sampleRate: sampleRate) else {
            return try Data(contentsOf: url)
        }

        let cleanedFrameLength = activeRange.upperBound - activeRange.lowerBound
        guard cleanedFrameLength > Int(sampleRate * 0.12),
              let cleanedBuffer = AVAudioPCMBuffer(pcmFormat: sourceBuffer.format, frameCapacity: AVAudioFrameCount(cleanedFrameLength)),
              let cleanedChannels = cleanedBuffer.floatChannelData else {
            return try Data(contentsOf: url)
        }

        let noiseGateThreshold = noiseThreshold(from: windowLevels) * 0.8
        let fadeFrames = min(cleanedFrameLength / 2, max(1, Int(sampleRate * 0.015)))

        for channelIndex in 0..<Int(sourceBuffer.format.channelCount) {
            let sourceChannel = sourceChannels[channelIndex]
            let cleanedChannel = cleanedChannels[channelIndex]

            for sourceFrame in activeRange {
                let outputFrame = sourceFrame - activeRange.lowerBound
                let windowIndex = min(windowLevels.count - 1, sourceFrame / windowSize)
                let noiseGateGain: Float = windowLevels[windowIndex] < noiseGateThreshold ? 0.08 : 1
                cleanedChannel[outputFrame] = sourceChannel[sourceFrame] * noiseGateGain * fadeGain(for: outputFrame, frameLength: cleanedFrameLength, fadeFrames: fadeFrames)
            }
        }

        cleanedBuffer.frameLength = AVAudioFrameCount(cleanedFrameLength)

        let cleanedURL = FileManager.default.temporaryDirectory.appendingPathComponent("talk-card-clean-\(UUID().uuidString).caf")
        let cleanedFile = try AVAudioFile(forWriting: cleanedURL, settings: sourceBuffer.format.settings)
        try cleanedFile.write(from: cleanedBuffer)
        let cleanedData = try Data(contentsOf: cleanedURL)
        try? FileManager.default.removeItem(at: cleanedURL)
        return cleanedData
    }

    private func rmsLevels(
        for channels: UnsafePointer<UnsafeMutablePointer<Float>>,
        channelCount: Int,
        frameLength: Int,
        windowSize: Int
    ) -> [Float] {
        stride(from: 0, to: frameLength, by: windowSize).map { windowStart in
            let windowEnd = min(frameLength, windowStart + windowSize)
            var sumOfSquares: Float = 0
            var sampleCount = 0

            for channelIndex in 0..<channelCount {
                let channel = channels[channelIndex]
                for frameIndex in windowStart..<windowEnd {
                    let sample = channel[frameIndex]
                    sumOfSquares += sample * sample
                    sampleCount += 1
                }
            }

            guard sampleCount > 0 else { return 0 }
            return sqrt(sumOfSquares / Float(sampleCount))
        }
    }

    private func activeFrameRange(from windowLevels: [Float], frameLength: Int, windowSize: Int, sampleRate: Double) -> Range<Int>? {
        guard windowLevels.isEmpty == false else { return nil }

        let threshold = noiseThreshold(from: windowLevels)
        guard let firstActiveWindow = windowLevels.firstIndex(where: { $0 >= threshold }),
              let lastActiveWindow = windowLevels.lastIndex(where: { $0 >= threshold }) else {
            return nil
        }

        let paddingFrames = Int(sampleRate * 0.08)
        let startFrame = max(0, firstActiveWindow * windowSize - paddingFrames)
        let endFrame = min(frameLength, (lastActiveWindow + 1) * windowSize + paddingFrames)

        guard startFrame < endFrame else { return nil }
        return startFrame..<endFrame
    }

    private func noiseThreshold(from windowLevels: [Float]) -> Float {
        let edgeWindowCount = min(8, max(1, windowLevels.count / 3))
        let edgeLevels = Array(windowLevels.prefix(edgeWindowCount) + windowLevels.suffix(edgeWindowCount)).sorted()
        let medianEdgeLevel = edgeLevels[edgeLevels.count / 2]
        return min(0.045, max(0.012, medianEdgeLevel * 2.8))
    }

    private func fadeGain(for frameIndex: Int, frameLength: Int, fadeFrames: Int) -> Float {
        guard fadeFrames > 1 else { return 1 }

        let fadeInGain = min(1, Float(frameIndex) / Float(fadeFrames))
        let fadeOutStart = frameLength - fadeFrames
        let fadeOutGain = frameIndex >= fadeOutStart ? max(0, Float(frameLength - frameIndex) / Float(fadeFrames)) : 1
        return min(fadeInGain, fadeOutGain)
    }
}
