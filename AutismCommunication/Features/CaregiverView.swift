import PhotosUI
import SwiftUI
import UIKit

struct CaregiverView: View {
    @Environment(CommunicationLibrary.self) private var library
    @Environment(CommunicationSettings.self) private var settings

    @State private var isAddingCard = false
    @State private var isAddingCategory = false
    @State private var editingCard: CommunicationCard?
    @State private var editingCategory: CommunicationCategory?
    @State private var passwordSetupRequest: CardLockRequest?
    @State private var lockAuthRequest: CardLockRequest?
    @State private var isAuthenticatingLockChange = false

    var body: some View {
        @Bindable var settings = settings

        Form {
            Section("Child handoff") {
                Toggle("Lock card editing", isOn: cardEditingLockBinding)
                    .disabled(isAuthenticatingLockChange)

                Text(settings.cardEditingLocked ? "Cards can be used, but editing and recording controls are hidden." : "When locked, Face ID or the caregiver password is required to edit or record cards.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Section("Communication") {
                Toggle("Speak card taps", isOn: $settings.speaksOnTap)
                Toggle("Haptic feedback", isOn: $settings.hapticsEnabled)
                Toggle("Game sounds", isOn: $settings.soundEffectsEnabled)
                Toggle("Large cards", isOn: $settings.largeCards)
                Toggle("Gentle celebrations", isOn: $settings.gentleCelebrations)
            }
            .disabled(settings.cardEditingLocked)
            .opacity(settings.cardEditingLocked ? 0.45 : 1)

            Section("Custom cards") {
                Button {
                    isAddingCard = true
                } label: {
                    Label("Add card", systemImage: "plus.circle.fill")
                }
                .disabled(settings.cardEditingLocked)
            }

            Section("Categories") {
                Button {
                    isAddingCategory = true
                } label: {
                    Label("Add category", systemImage: "folder.badge.plus")
                }
                .disabled(settings.cardEditingLocked)

                ForEach(library.categories) { category in
                    Button {
                        editingCategory = category
                    } label: {
                        CategorySettingsRow(category: category, cardCount: library.cards(in: category).count)
                    }
                    .buttonStyle(.plain)
                    .disabled(settings.cardEditingLocked)
                    .swipeActions {
                        if category.isBuiltIn == false && settings.isCardEditingAllowed {
                            Button(role: .destructive) {
                                library.deleteCustomCategory(category)
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            }

            ForEach(library.categories) { category in
                Section(category.title) {
                    ForEach(library.cards(in: category)) { card in
                        HStack(spacing: 8) {
                            Button {
                                editingCard = card
                            } label: {
                                CommunicationCardSettingsRow(card: card, isEditingAllowed: settings.isCardEditingAllowed)
                            }
                            .buttonStyle(.plain)
                            .disabled(settings.cardEditingLocked)

                            if settings.isCardEditingAllowed {
                                Button(role: .destructive) {
                                    library.deleteCard(card)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.headline)
                                        .foregroundStyle(.red)
                                        .frame(width: 44, height: 44)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Delete \(card.title)")
                            }
                        }
                        .swipeActions {
                            if settings.isCardEditingAllowed {
                                Button(role: .destructive) {
                                    library.deleteCard(card)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }

            Section("Starter scripts") {
                ScriptRow(title: "Request", cards: "I + want + water + please")
                ScriptRow(title: "Regulation", cards: "I + need + a break")
                ScriptRow(title: "Feelings", cards: "I + feel + happy")
            }
        }
        .navigationTitle("Caregiver")
        .sheet(isPresented: $isAddingCard) {
            NavigationStack {
                CommunicationCardEditorView(card: nil) { draft in
                    library.addCustomCard(draft)
                }
            }
        }
        .sheet(isPresented: $isAddingCategory) {
            NavigationStack {
                CommunicationCategoryEditorView(category: nil) { draft in
                    library.addCustomCategory(
                        title: draft.title,
                        symbolName: draft.symbolName,
                        defaultEmoji: draft.defaultEmoji,
                        tintComponents: draft.tintComponents
                    )
                }
            }
        }
        .sheet(item: $editingCard) { card in
            NavigationStack {
                CommunicationCardEditorView(card: card) { draft in
                    library.updateCard(card, with: draft)
                }
            }
        }
        .sheet(item: $editingCategory) { category in
            NavigationStack {
                CommunicationCategoryEditorView(category: category) { draft in
                    library.updateCategory(
                        category,
                        title: draft.title,
                        symbolName: draft.symbolName,
                        defaultEmoji: draft.defaultEmoji,
                        tintComponents: draft.tintComponents
                    )
                }
            }
        }
        .sheet(item: $passwordSetupRequest) { request in
            NavigationStack {
                CaregiverPasswordSetupView {
                    settings.setCaregiverPassword($0)
                    settings.cardEditingLocked = request.desiredLocked
                    passwordSetupRequest = nil
                }
            }
        }
        .sheet(item: $lockAuthRequest) { request in
            NavigationStack {
                CaregiverAuthenticationView(
                    desiredLocked: request.desiredLocked,
                    settings: settings
                ) {
                    settings.cardEditingLocked = request.desiredLocked
                    lockAuthRequest = nil
                }
            }
        }
    }

    private var cardEditingLockBinding: Binding<Bool> {
        Binding(
            get: { settings.cardEditingLocked },
            set: { desiredLocked in
                guard desiredLocked != settings.cardEditingLocked else { return }

                let request = CardLockRequest(desiredLocked: desiredLocked)
                if settings.hasCaregiverPassword {
                    authenticateLockChange(request)
                } else {
                    passwordSetupRequest = request
                }
            }
        )
    }

    private func authenticateLockChange(_ request: CardLockRequest) {
        isAuthenticatingLockChange = true

        Task {
            let success = await settings.authenticateWithBiometrics(reason: request.desiredLocked ? "Lock card editing controls." : "Unlock card editing controls.")

            await MainActor.run {
                isAuthenticatingLockChange = false
                if success {
                    settings.cardEditingLocked = request.desiredLocked
                } else {
                    lockAuthRequest = request
                }
            }
        }
    }
}

private struct CardLockRequest: Identifiable {
    let id = UUID()
    let desiredLocked: Bool
}

private struct CommunicationCardSettingsRow: View {
    let card: CommunicationCard
    let isEditingAllowed: Bool

    var body: some View {
        HStack(spacing: 12) {
            CommunicationCardVisualView(card: card, width: 36, height: 36, emojiFontSize: 24)
                .background(card.category.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 3) {
                Text(card.title)
                    .font(.headline)
                    .foregroundStyle(.primary)

                Text(card.phrase.isEmpty ? "Recorded voice card" : card.phrase)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if card.hasRecordedAudio {
                Image(systemName: "mic.fill")
                    .foregroundStyle(card.category.tint)
                    .accessibilityLabel("Has recording")
            }

            Image(systemName: isEditingAllowed ? "pencil" : "lock.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
    }
}

private struct CategorySettingsRow: View {
    let category: CommunicationCategory
    let cardCount: Int

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: category.symbolName)
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(category.tint, in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 3) {
                Text(category.title)
                    .font(.headline)
                    .foregroundStyle(.primary)

                Text("\(cardCount) card\(cardCount == 1 ? "" : "s")")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(category.defaultEmoji)
                .font(.title3)

            Image(systemName: "pencil")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 4)
    }
}

private struct ScriptRow: View {
    let title: String
    let cards: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.headline)
            Text(cards)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

private struct CommunicationCategoryDraft {
    var title: String
    var symbolName: String
    var defaultEmoji: String
    var tintComponents: ColorComponents
}

private struct CommunicationCategoryEditorView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var title: String
    @State private var symbolName: String
    @State private var defaultEmoji: String
    @State private var tintComponents: ColorComponents

    private let category: CommunicationCategory?
    private let onSave: (CommunicationCategoryDraft) -> Void

    init(category: CommunicationCategory?, onSave: @escaping (CommunicationCategoryDraft) -> Void) {
        self.category = category
        self.onSave = onSave

        _title = State(initialValue: category?.title ?? "")
        _symbolName = State(initialValue: category?.symbolName ?? "square.grid.2x2")
        _defaultEmoji = State(initialValue: category?.defaultEmoji ?? "💬")
        _tintComponents = State(initialValue: category?.tintComponents ?? Self.tintPresets[0])
    }

    var body: some View {
        Form {
            Section("Category") {
                TextField("Name", text: $title)
                    .textInputAutocapitalization(.words)
                TextField("SF Symbol", text: $symbolName)
                    .textInputAutocapitalization(.never)
                TextField("Emoji", text: $defaultEmoji)
                    .textInputAutocapitalization(.never)
            }

            Section("Color") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 10)], spacing: 10) {
                    ForEach(Self.tintPresets, id: \.self) { tint in
                        Button {
                            tintComponents = tint
                        } label: {
                            Circle()
                                .fill(tint.color)
                                .frame(width: 34, height: 34)
                                .overlay {
                                    Circle()
                                        .stroke(tintComponents == tint ? Color.primary : Color.clear, lineWidth: 3)
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Choose color")
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Preview") {
                Label(trimmedTitle.isEmpty ? "Category" : trimmedTitle, systemImage: trimmedSymbolName.isEmpty ? "square.grid.2x2" : trimmedSymbolName)
                    .foregroundStyle(tintComponents.color)
                Text(trimmedEmoji.isEmpty ? "💬" : trimmedEmoji)
                    .font(.largeTitle)
            }
        }
        .navigationTitle(category == nil ? "New Category" : "Edit Category")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    dismiss()
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(category == nil ? "Add" : "Save") {
                    onSave(
                        CommunicationCategoryDraft(
                            title: trimmedTitle,
                            symbolName: trimmedSymbolName,
                            defaultEmoji: trimmedEmoji,
                            tintComponents: tintComponents
                        )
                    )
                    dismiss()
                }
                .disabled(trimmedTitle.isEmpty || trimmedSymbolName.isEmpty)
            }
        }
    }

    private var trimmedTitle: String {
        title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedSymbolName: String {
        symbolName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedEmoji: String {
        defaultEmoji.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let tintPresets = [
        ColorComponents(red: 0.13, green: 0.42, blue: 0.60),
        ColorComponents(red: 0.73, green: 0.25, blue: 0.27),
        ColorComponents(red: 0.74, green: 0.47, blue: 0.13),
        ColorComponents(red: 0.36, green: 0.39, blue: 0.67),
        ColorComponents(red: 0.17, green: 0.52, blue: 0.39),
        ColorComponents(red: 0.44, green: 0.34, blue: 0.22),
        ColorComponents(red: 0.18, green: 0.48, blue: 0.82),
        ColorComponents(red: 0.58, green: 0.29, blue: 0.74),
        ColorComponents(red: 0.13, green: 0.55, blue: 0.52)
    ]
}

private struct CaregiverPasswordSetupView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var password = ""
    @State private var confirmation = ""

    let onSave: (String) -> Void

    var body: some View {
        Form {
            Section("Caregiver password") {
                SecureField("Password", text: $password)
                    .textContentType(.newPassword)
                SecureField("Confirm password", text: $confirmation)
                    .textContentType(.newPassword)
            }

            Section {
                Text("This password unlocks card editing when Face ID is unavailable.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Set Password")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    dismiss()
                }
            }

            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    onSave(password)
                    dismiss()
                }
                .disabled(!isValid)
            }
        }
    }

    private var isValid: Bool {
        password.count >= 4 && password == confirmation
    }
}

private struct CaregiverAuthenticationView: View {
    @Environment(\.dismiss) private var dismiss

    @State private var password = ""
    @State private var errorMessage: String?

    let desiredLocked: Bool
    let settings: CommunicationSettings
    let onAuthenticated: () -> Void

    var body: some View {
        Form {
            Section(desiredLocked ? "Lock editing" : "Unlock editing") {
                SecureField("Caregiver password", text: $password)
                    .textContentType(.password)

                Button("Use Password") {
                    authenticateWithPassword()
                }
                .disabled(password.isEmpty)
            }

            if let errorMessage {
                Section {
                    Text(errorMessage)
                        .font(.subheadline)
                        .foregroundStyle(.red)
                }
            }
        }
        .navigationTitle("Password Required")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    dismiss()
                }
            }
        }
    }

    private func authenticateWithPassword() {
        if settings.validateCaregiverPassword(password) {
            onAuthenticated()
            dismiss()
        } else {
            errorMessage = "That password did not match."
        }
    }
}

struct CommunicationCardEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(CommunicationLibrary.self) private var library

    @State private var audioRecorder = AudioRecorder()
    @State private var title = ""
    @State private var phrase = ""
    @State private var category: CommunicationCategory = .needs
    @State private var emoji = "💬"
    @State private var emojiSearchText = ""
    @State private var recordingData: Data?
    @State private var stickerData: Data?
    @State private var stickerPickerItem: PhotosPickerItem?

    private let card: CommunicationCard?
    private let onSave: (CommunicationCardDraft) -> Void

    init(card: CommunicationCard?, initialDraft: CommunicationCardDraft = CommunicationCardDraft(), onSave: @escaping (CommunicationCardDraft) -> Void) {
        self.card = card
        self.onSave = onSave

        _title = State(initialValue: card?.title ?? initialDraft.title)
        _phrase = State(initialValue: card?.phrase ?? initialDraft.phrase)
        _category = State(initialValue: card?.category ?? initialDraft.category)
        _emoji = State(initialValue: card?.displayEmoji ?? initialDraft.emoji)
        _recordingData = State(initialValue: card?.audioData ?? initialDraft.audioData)
        _stickerData = State(initialValue: card?.stickerData ?? initialDraft.stickerData)
    }

    var body: some View {
        Form {
            Section("Card") {
                TextField("Label", text: $title)
                    .textInputAutocapitalization(.words)
                TextField("Spoken phrase", text: $phrase)
                    .textInputAutocapitalization(.sentences)
                Picker("Category", selection: $category) {
                    ForEach(library.categories) { category in
                        Label(category.title, systemImage: category.symbolName)
                            .tag(category)
                    }
                }
            }

            Section("Recording") {
                HStack(spacing: 12) {
                    Image(systemName: audioRecorder.isRecording ? "waveform.circle.fill" : "mic.circle.fill")
                        .font(.title)
                        .foregroundStyle(audioRecorder.isRecording ? .red : category.tint)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(audioRecorder.isRecording ? "Recording" : "Voice message")
                            .font(.headline)
                        Text(recordingData == nil ? "Optional recording for this card" : "Recording ready")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Button(audioRecorder.isRecording ? "Stop Recording" : "Start Recording") {
                    if audioRecorder.isRecording {
                        audioRecorder.stopRecording()
                    } else {
                        audioRecorder.startRecording()
                    }
                }
                .foregroundStyle(audioRecorder.isRecording ? .red : category.tint)

                Button("Play Recording") {
                    audioRecorder.play(data: recordingData)
                }
                .disabled(recordingData == nil || audioRecorder.isRecording)

                Button("Clear Recording", role: .destructive) {
                    audioRecorder.clearRecording()
                    recordingData = nil
                }
                .disabled(recordingData == nil || audioRecorder.isRecording)
            }

            Section("Sticker") {
                HStack(spacing: 12) {
                    StickerPreview(stickerData: stickerData, fallbackEmoji: emoji, tint: category.tint)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(stickerData == nil ? "No sticker" : "Sticker ready")
                            .font(.headline)
                        Text("Photos are cropped square automatically")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                PhotosPicker(selection: $stickerPickerItem, matching: .images) {
                    Label(stickerData == nil ? "Choose Photo" : "Replace Photo", systemImage: "photo.badge.plus")
                }
                .disabled(audioRecorder.isRecording)

                Button("Clear Sticker", role: .destructive) {
                    stickerData = nil
                    stickerPickerItem = nil
                }
                .disabled(stickerData == nil || audioRecorder.isRecording)
            }

            Section("Emoji") {
                HStack(spacing: 12) {
                    StickerPreview(stickerData: nil, fallbackEmoji: emoji, tint: category.tint)

                    TextField("Search emoji", text: $emojiSearchText)
                        .textInputAutocapitalization(.never)
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 52), spacing: 8)], spacing: 8) {
                    ForEach(emojiSuggestions, id: \.self) { suggestion in
                        Button {
                            emoji = suggestion
                        } label: {
                            Text(suggestion)
                                .font(.system(size: 28))
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(emoji == suggestion ? category.tint.opacity(0.18) : Color(.secondarySystemGroupedBackground))
                                )
                                .overlay {
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(emoji == suggestion ? category.tint.opacity(0.45) : .clear, lineWidth: 1)
                                }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .navigationTitle(card == nil ? "New Card" : "Edit Card")
        .interactiveDismissDisabled(audioRecorder.isRecording)
        .dropDestination(for: StickerImage.self) { stickers, _ in
            guard audioRecorder.isRecording == false, let sticker = stickers.first else { return false }
            stickerData = sticker.data
            return true
        }
        .onChange(of: audioRecorder.lastRecordingData) { _, newValue in
            guard let newValue else { return }
            recordingData = newValue
        }
        .onChange(of: stickerPickerItem) { _, newValue in
            loadSticker(from: newValue)
        }
        .onChange(of: title) { _, newValue in
            guard shouldAutoSelectEmoji else { return }
            if let suggested = CommunicationEmojiLibrary.suggestedEmoji(for: newValue) {
                emoji = suggested
            }
        }
        .alert("Recording Error", isPresented: recordingErrorBinding) {
            Button("OK", role: .cancel) {
                audioRecorder.errorMessage = nil
            }
        } message: {
            Text(audioRecorder.errorMessage ?? "Please try again.")
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    if audioRecorder.isRecording {
                        audioRecorder.stopRecording()
                    }
                    dismiss()
                }
                .disabled(audioRecorder.isRecording)
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(card == nil ? "Add" : "Save") {
                    onSave(
                        CommunicationCardDraft(
                            title: normalizedTitle,
                            phrase: normalizedPhrase,
                            category: category,
                            emoji: emoji,
                            audioData: recordingData,
                            stickerData: stickerData
                        )
                    )
                    dismiss()
                }
                .disabled(isSaveDisabled)
            }
        }
    }

    private var normalizedTitle: String {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedTitle.isEmpty == false {
            return trimmedTitle
        }

        return String(phrase.prefix(32)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isSaveDisabled: Bool {
        audioRecorder.isRecording ||
            normalizedTitle.isEmpty
    }

    private var normalizedPhrase: String {
        let trimmedPhrase = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedPhrase.isEmpty ? normalizedTitle : trimmedPhrase
    }

    private var shouldAutoSelectEmoji: Bool {
        let trimmedEmoji = emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedEmoji.isEmpty || trimmedEmoji == "💬" || trimmedEmoji == card?.displayEmoji
    }

    private var emojiSuggestions: [String] {
        CommunicationEmojiLibrary.suggestions(for: [title, phrase, emojiSearchText].joined(separator: " "))
    }

    private var recordingErrorBinding: Binding<Bool> {
        Binding(
            get: { audioRecorder.errorMessage != nil },
            set: { isPresented in
                if !isPresented {
                    audioRecorder.errorMessage = nil
                }
            }
        )
    }

    private func loadSticker(from item: PhotosPickerItem?) {
        guard let item else { return }

        Task {
            guard let sticker = try? await item.loadTransferable(type: StickerImage.self) else { return }

            await MainActor.run {
                stickerData = sticker.data
            }
        }
    }
}

private struct StickerPreview: View {
    let stickerData: Data?
    let fallbackEmoji: String
    let tint: Color

    var body: some View {
        Group {
            if let stickerData, let image = UIImage(data: stickerData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Text(fallbackEmoji.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "💬" : fallbackEmoji)
                    .font(.system(size: 44))
            }
        }
        .frame(width: 66, height: 66)
        .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

#Preview {
    NavigationStack {
        CaregiverView()
            .environment(CommunicationLibrary())
            .environment(CommunicationSettings())
    }
}
