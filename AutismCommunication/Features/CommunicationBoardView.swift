import SwiftUI
import UIKit

struct CommunicationBoardView: View {
    @Environment(CommunicationLibrary.self) private var library
    @Environment(CommunicationSettings.self) private var settings
    @Environment(SpeechService.self) private var speech

    @State private var selectedCategoryID = CommunicationCategory.core.id
    @State private var editingCard: CommunicationCard?
    @State private var audioRecorder = AudioRecorder()
    @State private var recordingCardID: String?

    private var columns: [GridItem] {
        [
            GridItem(.adaptive(minimum: settings.largeCards ? 132 : 104), spacing: 14)
        ]
    }

    private var selectedCategory: CommunicationCategory {
        library.categories.first { $0.id == selectedCategoryID } ?? library.categories.first ?? .core
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(library.categories) { category in
                            CategoryButton(
                                category: category,
                                isSelected: selectedCategoryID == category.id,
                                action: { selectedCategoryID = category.id }
                            )
                        }
                    }
                    .padding(.horizontal)
                }

                LazyVGrid(columns: columns, spacing: 14) {
                    ForEach(library.cards(in: selectedCategory)) { card in
                        CommunicationCardButton(
                            card: card,
                            large: settings.largeCards,
                            isPlaying: speech.playingCardID == card.id,
                            isDisabled: speech.playingCardID != nil || audioRecorder.isRecording
                        ) {
                            choose(card)
                        }
                        .overlay(alignment: .topLeading) {
                            if settings.isCardEditingAllowed {
                                Button {
                                    toggleRecording(for: card)
                                } label: {
                                    CardFloatingBadge(
                                        systemImage: recordingCardID == card.id && audioRecorder.isRecording ? "stop.fill" : (card.hasRecordedAudio ? "mic.fill" : "mic.badge.plus"),
                                        tint: recordingCardID == card.id && audioRecorder.isRecording ? .red : card.category.tint,
                                        accessibilityLabel: recordingCardID == card.id && audioRecorder.isRecording ? "Stop recording" : (card.hasRecordedAudio ? "Update recording" : "Add recording")
                                    )
                                }
                                .buttonStyle(.plain)
                                .disabled(speech.playingCardID != nil || (audioRecorder.isRecording && recordingCardID != card.id))
                                .padding(8)
                            } else if card.hasRecordedAudio {
                                CardFloatingBadge(
                                    systemImage: speech.playingCardID == card.id ? "waveform" : "mic.fill",
                                    tint: card.category.tint,
                                    accessibilityLabel: speech.playingCardID == card.id ? "Playing recording" : "Has recording"
                                )
                                .padding(8)
                            }
                        }
                        .overlay(alignment: .topTrailing) {
                            if settings.isCardEditingAllowed {
                                Button {
                                    editingCard = card
                                } label: {
                                    CardFloatingBadge(
                                        systemImage: "pencil",
                                        tint: card.category.tint,
                                        accessibilityLabel: "Edit card"
                                    )
                                }
                                .buttonStyle(.plain)
                                .disabled(speech.playingCardID != nil || audioRecorder.isRecording)
                                .padding(8)
                            }
                        }
                        .overlay(alignment: .bottomTrailing) {
                            if settings.isCardEditingAllowed {
                                Button {
                                    deleteCard(card)
                                } label: {
                                    CardFloatingBadge(
                                        systemImage: "trash",
                                        tint: .red,
                                        accessibilityLabel: "Delete card"
                                    )
                                }
                                .buttonStyle(.plain)
                                .disabled(speech.playingCardID != nil || audioRecorder.isRecording)
                                .padding(8)
                            }
                        }
                    }
                }
                .padding(.horizontal)
            }
            .padding(.vertical, 16)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Talk Board")
        .onChange(of: audioRecorder.lastRecordingData) { _, newValue in
            guard let newValue, let recordingCardID else { return }
            updateRecording(for: recordingCardID, audioData: newValue)
            self.recordingCardID = nil
        }
        .alert("Recording Error", isPresented: recordingErrorBinding) {
            Button("OK", role: .cancel) {
                audioRecorder.errorMessage = nil
                recordingCardID = nil
            }
        } message: {
            Text(audioRecorder.errorMessage ?? "Please try again.")
        }
        .sheet(item: $editingCard) { card in
            NavigationStack {
                CommunicationCardEditorView(card: card) { draft in
                    library.updateCard(card, with: draft)
                }
            }
        }
    }

    private func choose(_ card: CommunicationCard) {
        guard speech.playingCardID == nil, audioRecorder.isRecording == false else { return }

        speech.tapFeedback(enabled: settings.hapticsEnabled)

        if let audioData = card.audioData {
            speech.playRecording(audioData, for: card.id)
        } else if settings.speaksOnTap {
            speech.speak(card.phrase)
        }
    }

    private func deleteCard(_ card: CommunicationCard) {
        guard settings.isCardEditingAllowed else { return }

        if recordingCardID == card.id {
            recordingCardID = nil
        }

        library.deleteCard(card)
        speech.tapFeedback(enabled: settings.hapticsEnabled)
    }

    private func toggleRecording(for card: CommunicationCard) {
        guard settings.isCardEditingAllowed else { return }

        speech.stopRecordingPlayback()
        speech.tapFeedback(enabled: settings.hapticsEnabled)

        if audioRecorder.isRecording && recordingCardID == card.id {
            audioRecorder.stopRecording()
        } else if audioRecorder.isRecording == false {
            recordingCardID = card.id
            audioRecorder.startRecording()
        }
    }

    private func updateRecording(for cardID: String, audioData: Data?) {
        guard let card = library.allCards.first(where: { $0.id == cardID }) else { return }

        library.updateCard(
            card,
            with: CommunicationCardDraft(
                title: card.title,
                phrase: card.phrase,
                category: card.category,
                emoji: card.displayEmoji,
                audioData: audioData,
                stickerData: card.stickerData
            )
        )
    }

    private var recordingErrorBinding: Binding<Bool> {
        Binding(
            get: { audioRecorder.errorMessage != nil },
            set: { isPresented in
                if !isPresented {
                    audioRecorder.errorMessage = nil
                    recordingCardID = nil
                }
            }
        )
    }
}

struct CardFloatingBadge: View {
    let systemImage: String
    let tint: Color
    let accessibilityLabel: String

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 32, height: 32)
            .background(tint.opacity(0.82), in: Circle())
            .accessibilityLabel(accessibilityLabel)
    }
}

private struct CategoryButton: View {
    let category: CommunicationCategory
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(category.title, systemImage: category.symbolName)
                .font(.headline)
                .foregroundStyle(isSelected ? .white : category.tint)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(isSelected ? category.tint : category.tint.opacity(0.14), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct CommunicationCardButton: View {
    let card: CommunicationCard
    let large: Bool
    var isPlaying = false
    var isDisabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 12) {
                CommunicationCardVisualView(
                    card: card,
                    width: large ? 68 : 56,
                    height: large ? 56 : 44,
                    emojiFontSize: large ? 48 : 38
                )
                .frame(maxWidth: .infinity)

                Text(card.title)
                    .font(large ? .title3.weight(.bold) : .headline.weight(.bold))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: large ? 54 : 42)
            }
            .foregroundStyle(card.category.tint)
            .padding(14)
            .frame(maxWidth: .infinity)
            .frame(height: large ? 150 : 124)
            .background(isPlaying ? card.category.tint.opacity(0.18) : Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(card.category.tint.opacity(isPlaying ? 0.68 : 0.28), lineWidth: 2)
            }
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .accessibilityLabel(card.title)
        .accessibilityHint(card.phrase)
    }
}

struct CommunicationCardVisualView: View {
    let card: CommunicationCard
    let width: CGFloat
    let height: CGFloat
    let emojiFontSize: CGFloat

    var body: some View {
        if let stickerData = card.stickerData, let sticker = UIImage(data: stickerData) {
            Image(uiImage: sticker)
                .resizable()
                .scaledToFill()
                .frame(width: width, height: height)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .accessibilityLabel("\(card.title) sticker")
        } else {
            Text(card.displayEmoji)
                .font(.system(size: emojiFontSize))
                .frame(width: width, height: height)
                .accessibilityLabel(card.displayEmoji)
        }
    }
}

#Preview {
    NavigationStack {
        CommunicationBoardView()
            .environment(CommunicationLibrary())
            .environment(CommunicationSettings())
            .environment(SpeechService())
    }
}
