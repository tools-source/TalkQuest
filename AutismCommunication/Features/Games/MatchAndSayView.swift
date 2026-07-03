import SwiftUI
import UIKit

struct MatchAndSayView: View {
    @Environment(CommunicationLibrary.self) private var library
    @Environment(CommunicationSettings.self) private var settings
    @Environment(SpeechService.self) private var speech

    @State private var round: MatchRound?
    @State private var starsEarned = 0
    @State private var selectedCategoryID: String?
    @State private var solvedChoiceID: String?
    @State private var wiggles: [String: Int] = [:]
    @State private var showsCelebration = false
    @State private var audioRecorder = AudioRecorder()
    @State private var recordingTarget: MatchRecordingTarget?
    @State private var advanceTask: Task<Void, Never>?
    @State private var promptTask: Task<Void, Never>?

    private static let starsPerCelebration = 5

    private var choiceColumns: [GridItem] {
        [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                starRow

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        FilterChip(title: "All", tint: .secondary, isSelected: selectedCategoryID == nil) {
                            selectCategory(nil)
                        }

                        ForEach(library.categories) { category in
                            FilterChip(title: category.title, tint: category.tint, isSelected: selectedCategoryID == category.id) {
                                selectCategory(category.id)
                            }
                        }
                    }
                    .padding(.horizontal)
                }

                if let round {
                    targetCard(for: round.target)

                    LazyVGrid(columns: choiceColumns, spacing: 14) {
                        ForEach(round.choices) { choice in
                            choiceButton(for: choice, target: round.target)
                        }
                    }
                    .padding(.horizontal)
                } else {
                    ContentUnavailableView(
                        "Not enough cards",
                        systemImage: "square.grid.2x2",
                        description: Text("Add a few more cards with different pictures to play this game.")
                    )
                    .padding(.top, 40)
                }
            }
            .padding(.vertical, 16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Match & Say")
        .navigationBarTitleDisplayMode(.inline)
        .overlay {
            if showsCelebration {
                celebrationOverlay
            }
        }
        .onAppear {
            if round == nil {
                startNextRound()
            }
        }
        .onDisappear {
            advanceTask?.cancel()
            promptTask?.cancel()
            speech.stopRecordingPlayback()
        }
        .onChange(of: audioRecorder.lastRecordingData) { _, newValue in
            guard let newValue else { return }
            switch recordingTarget {
            case .prompt:
                settings.matchPromptAudioData = newValue
            case .celebration:
                settings.matchCelebrationAudioData = newValue
            case nil:
                break
            }
            recordingTarget = nil
        }
        .alert("Recording Error", isPresented: recordingErrorBinding) {
            Button("OK", role: .cancel) {
                audioRecorder.errorMessage = nil
                recordingTarget = nil
            }
        } message: {
            Text(audioRecorder.errorMessage ?? "Please try again.")
        }
    }

    private var starRow: some View {
        HStack(spacing: 12) {
            ForEach(0..<Self.starsPerCelebration, id: \.self) { index in
                Image(systemName: index < starsEarned ? "star.fill" : "star")
                    .font(.title2)
                    .foregroundStyle(index < starsEarned ? Color.yellow : Color.secondary.opacity(0.35))
                    .scaleEffect(index == starsEarned - 1 ? 1.18 : 1)
            }
        }
        .animation(.spring(duration: 0.5, bounce: 0.35), value: starsEarned)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(starsEarned) of \(Self.starsPerCelebration) stars earned")
    }

    private func targetCard(for target: CommunicationCard) -> some View {
        VStack(spacing: 10) {
            Text("Listen and match")
                .font(.headline)
                .foregroundStyle(.secondary)

            CommunicationCardVisualView(card: target, width: 88, height: 72, emojiFontSize: 72)

            Text(target.title)
                .font(.title.weight(.bold))
                .foregroundStyle(target.category.tint)

            Button {
                playPrompt(for: target)
            } label: {
                Label("Hear it", systemImage: "speaker.wave.2.fill")
                    .font(.headline)
            }
            .buttonStyle(.bordered)
            .tint(target.category.tint)
            .disabled(audioRecorder.isRecording)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(target.category.tint.opacity(0.3), lineWidth: 2)
        }
        .overlay(alignment: .topLeading) {
            if settings.isCardEditingAllowed {
                Button {
                    togglePromptRecording()
                } label: {
                    CardFloatingBadge(
                        systemImage: promptRecordingSystemImage,
                        tint: recordingTarget == .prompt && audioRecorder.isRecording ? .red : target.category.tint,
                        accessibilityLabel: promptRecordingAccessibilityLabel
                    )
                }
                .buttonStyle(.plain)
                .disabled(speech.playingCardID != nil || (audioRecorder.isRecording && recordingTarget != .prompt))
                .padding(8)
            } else if settings.matchPromptAudioData != nil {
                CardFloatingBadge(
                    systemImage: "mic.fill",
                    tint: target.category.tint,
                    accessibilityLabel: "Prompt recording ready"
                )
                .padding(8)
            }
        }
        .padding(.horizontal)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Listen and match \(target.title)")
    }

    private func choiceButton(for choice: CommunicationCard, target: CommunicationCard) -> some View {
        CommunicationCardButton(
            card: choice,
            large: settings.largeCards,
            isPlaying: solvedChoiceID == choice.id,
            isDisabled: solvedChoiceID != nil || audioRecorder.isRecording
        ) {
            handleChoice(choice, target: target)
        }
        .overlay(alignment: .topTrailing) {
            if solvedChoiceID == choice.id {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(.white, .green)
                    .padding(8)
                    .transition(.scale.combined(with: .opacity))
                    .accessibilityHidden(true)
            }
        }
        .scaleEffect(solvedChoiceID == choice.id ? 1.05 : 1)
        .opacity(solvedChoiceID == nil || solvedChoiceID == choice.id ? 1 : 0.45)
        .animation(.spring(duration: 0.45, bounce: 0.35), value: solvedChoiceID)
        .modifier(ShakeEffect(animatableData: CGFloat(wiggles[choice.id, default: 0])))
        .animation(.linear(duration: 0.35), value: wiggles[choice.id, default: 0])
    }

    private var celebrationOverlay: some View {
        ZStack {
            Color.black.opacity(0.25)
                .ignoresSafeArea()

            VStack(spacing: 16) {
                HStack(spacing: 8) {
                    ForEach(0..<Self.starsPerCelebration, id: \.self) { _ in
                        Image(systemName: "star.fill")
                            .font(.title)
                            .foregroundStyle(.yellow)
                    }
                }

                Text("You did it!")
                    .font(.largeTitle.weight(.bold))

                Text("Five stars. Great matching!")
                    .font(.headline)
                    .foregroundStyle(.secondary)

                Button {
                    playAgain()
                } label: {
                    Label("Play more", systemImage: "arrow.clockwise")
                        .font(.title3.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .disabled(audioRecorder.isRecording)
            }
            .padding(28)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            .overlay(alignment: .topLeading) {
                if settings.isCardEditingAllowed {
                    Button {
                        toggleCelebrationRecording()
                    } label: {
                        CardFloatingBadge(
                            systemImage: celebrationRecordingSystemImage,
                            tint: recordingTarget == .celebration && audioRecorder.isRecording ? .red : CommunicationCategory.actions.tint,
                            accessibilityLabel: celebrationRecordingAccessibilityLabel
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(speech.playingCardID != nil || (audioRecorder.isRecording && recordingTarget != .celebration))
                    .padding(8)
                } else if settings.matchCelebrationAudioData != nil {
                    CardFloatingBadge(
                        systemImage: "mic.fill",
                        tint: CommunicationCategory.actions.tint,
                        accessibilityLabel: "Celebration recording ready"
                    )
                    .padding(8)
                }
            }
            .padding(.horizontal, 32)
            .transition(settings.gentleCelebrations ? .opacity : .scale.combined(with: .opacity))
        }
        .onAppear {
            if settings.speaksOnTap {
                playCelebrationMessage()
            }
        }
    }

    // MARK: - Game logic

    private var cardPool: [CommunicationCard] {
        var seenEmojis = Set<String>()
        return library.allCards
            .filter { selectedCategoryID == nil || $0.category.id == selectedCategoryID }
            .filter { seenEmojis.insert($0.displayEmoji).inserted }
    }

    private func makeRound(avoiding previousTargetID: String?) -> MatchRound? {
        let pool = cardPool
        guard pool.count >= 2 else { return nil }

        var targetCandidates = pool.filter { $0.id != previousTargetID }
        if targetCandidates.isEmpty {
            targetCandidates = pool
        }
        guard let target = targetCandidates.randomElement() else { return nil }

        let distractors = pool
            .filter { $0.id != target.id }
            .shuffled()
            .prefix(3)

        return MatchRound(target: target, choices: ([target] + distractors).shuffled())
    }

    private func startNextRound() {
        advanceTask?.cancel()
        promptTask?.cancel()
        speech.stopRecordingPlayback()
        solvedChoiceID = nil
        wiggles.removeAll()

        round = makeRound(avoiding: round?.target.id)

        if let target = round?.target, settings.speaksOnTap {
            playPrompt(for: target)
        }
    }

    private func playPrompt(for target: CommunicationCard) {
        guard audioRecorder.isRecording == false else { return }

        promptTask?.cancel()
        speech.stopRecordingPlayback()

        promptTask = Task { @MainActor in
            await speech.playMatchPrompt(promptAudioData: settings.matchPromptAudioData, target: target)
        }
    }

    private func selectCategory(_ categoryID: String?) {
        guard categoryID != selectedCategoryID else { return }
        selectedCategoryID = categoryID
        startNextRound()
    }

    private func handleChoice(_ choice: CommunicationCard, target: CommunicationCard) {
        guard solvedChoiceID == nil else { return }

        if choice.id == target.id {
            solvedChoiceID = choice.id
            starsEarned += 1
            successHaptic()

            promptTask?.cancel()
            speech.stopRecordingPlayback()

            advanceTask = Task { @MainActor in
                await speech.playCardAndWait(choice)
                guard Task.isCancelled == false else { return }

                if starsEarned >= Self.starsPerCelebration {
                    withAnimation(.spring(duration: 0.4)) {
                        showsCelebration = true
                    }
                } else {
                    startNextRound()
                }
            }
        } else {
            wiggles[choice.id, default: 0] += 1
            speech.tapFeedback(enabled: settings.hapticsEnabled)
        }
    }

    private func togglePromptRecording() {
        guard settings.isCardEditingAllowed else { return }

        promptTask?.cancel()
        speech.stopRecordingPlayback()
        speech.tapFeedback(enabled: settings.hapticsEnabled)

        if audioRecorder.isRecording {
            audioRecorder.stopRecording()
        } else {
            recordingTarget = .prompt
            audioRecorder.startRecording()
        }
    }

    private func toggleCelebrationRecording() {
        guard settings.isCardEditingAllowed else { return }

        promptTask?.cancel()
        speech.stopRecordingPlayback()
        speech.tapFeedback(enabled: settings.hapticsEnabled)

        if audioRecorder.isRecording {
            audioRecorder.stopRecording()
        } else {
            recordingTarget = .celebration
            audioRecorder.startRecording()
        }
    }

    private func playCelebrationMessage() {
        guard audioRecorder.isRecording == false else { return }

        if let audioData = settings.matchCelebrationAudioData {
            speech.playRecording(audioData, for: "match-celebration")
        } else {
            speech.speak("You did it! Great matching!")
        }
    }

    private func playAgain() {
        starsEarned = 0
        withAnimation(.easeOut(duration: 0.25)) {
            showsCelebration = false
        }
        startNextRound()
    }

    private func successHaptic() {
        guard settings.hapticsEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private var recordingErrorBinding: Binding<Bool> {
        Binding(
            get: { audioRecorder.errorMessage != nil },
            set: { isPresented in
                if !isPresented {
                    audioRecorder.errorMessage = nil
                    recordingTarget = nil
                }
            }
        )
    }

    private var promptRecordingSystemImage: String {
        if recordingTarget == .prompt && audioRecorder.isRecording {
            return "stop.fill"
        }

        return settings.matchPromptAudioData == nil ? "mic.badge.plus" : "mic.fill"
    }

    private var promptRecordingAccessibilityLabel: String {
        if recordingTarget == .prompt && audioRecorder.isRecording {
            return "Stop recording prompt"
        }

        return settings.matchPromptAudioData == nil ? "Add prompt recording" : "Update prompt recording"
    }

    private var celebrationRecordingSystemImage: String {
        if recordingTarget == .celebration && audioRecorder.isRecording {
            return "stop.fill"
        }

        return settings.matchCelebrationAudioData == nil ? "mic.badge.plus" : "mic.fill"
    }

    private var celebrationRecordingAccessibilityLabel: String {
        if recordingTarget == .celebration && audioRecorder.isRecording {
            return "Stop recording celebration"
        }

        return settings.matchCelebrationAudioData == nil ? "Add celebration recording" : "Update celebration recording"
    }
}

private struct MatchRound: Equatable {
    let target: CommunicationCard
    let choices: [CommunicationCard]
}

private enum MatchRecordingTarget {
    case prompt
    case celebration
}

private struct FilterChip: View {
    let title: String
    let tint: Color
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .foregroundStyle(isSelected ? .white : tint)
                .padding(.horizontal, 14)
                .frame(height: 40)
                .background(isSelected ? tint : tint.opacity(0.14), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct ShakeEffect: GeometryEffect {
    var travel: CGFloat = 7
    var shakes: CGFloat = 3
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(
            CGAffineTransform(translationX: travel * sin(animatableData * .pi * shakes * 2), y: 0)
        )
    }
}

#Preview {
    NavigationStack {
        MatchAndSayView()
            .environment(CommunicationLibrary())
            .environment(CommunicationSettings())
            .environment(SpeechService())
    }
}
