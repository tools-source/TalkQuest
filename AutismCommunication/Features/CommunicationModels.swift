import Foundation
import Observation
import SwiftUI

struct CommunicationCategory: Codable, Hashable, Identifiable {
    let id: String
    let title: String
    let symbolName: String
    let defaultEmoji: String
    let tintComponents: ColorComponents

    var tint: Color {
        tintComponents.color
    }

    var isBuiltIn: Bool {
        Self.builtInIDs.contains(id)
    }

    init(
        id: String,
        title: String,
        symbolName: String,
        defaultEmoji: String,
        tintComponents: ColorComponents
    ) {
        self.id = id
        self.title = title
        self.symbolName = symbolName
        self.defaultEmoji = defaultEmoji
        self.tintComponents = tintComponents
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let legacyID = try? container.decode(String.self) {
            self = Self.category(for: legacyID)
            return
        }

        let keyedContainer = try decoder.container(keyedBy: CodingKeys.self)
        id = try keyedContainer.decode(String.self, forKey: .id)
        title = try keyedContainer.decode(String.self, forKey: .title)
        symbolName = try keyedContainer.decode(String.self, forKey: .symbolName)
        defaultEmoji = try keyedContainer.decode(String.self, forKey: .defaultEmoji)
        tintComponents = try keyedContainer.decode(ColorComponents.self, forKey: .tintComponents)
    }

    static let core = CommunicationCategory(
        id: "core",
        title: "Core",
        symbolName: "message",
        defaultEmoji: "💬",
        tintComponents: ColorComponents(red: 0.13, green: 0.42, blue: 0.60)
    )
    static let needs = CommunicationCategory(
        id: "needs",
        title: "Needs",
        symbolName: "heart",
        defaultEmoji: "💧",
        tintComponents: ColorComponents(red: 0.73, green: 0.25, blue: 0.27)
    )
    static let feelings = CommunicationCategory(
        id: "feelings",
        title: "Feelings",
        symbolName: "face.smiling",
        defaultEmoji: "😊",
        tintComponents: ColorComponents(red: 0.74, green: 0.47, blue: 0.13)
    )
    static let people = CommunicationCategory(
        id: "people",
        title: "People",
        symbolName: "person.2",
        defaultEmoji: "👋",
        tintComponents: ColorComponents(red: 0.36, green: 0.39, blue: 0.67)
    )
    static let actions = CommunicationCategory(
        id: "actions",
        title: "Actions",
        symbolName: "figure.walk",
        defaultEmoji: "▶️",
        tintComponents: ColorComponents(red: 0.17, green: 0.52, blue: 0.39)
    )
    static let places = CommunicationCategory(
        id: "places",
        title: "Places",
        symbolName: "mappin.and.ellipse",
        defaultEmoji: "🏠",
        tintComponents: ColorComponents(red: 0.44, green: 0.34, blue: 0.22)
    )

    static let allCases: [CommunicationCategory] = [.core, .needs, .feelings, .people, .actions, .places]

    private static let builtInIDs = Set(allCases.map(\.id))

    private static func category(for id: String) -> CommunicationCategory {
        allCases.first { $0.id == id } ?? .core
    }
}

struct ColorComponents: Codable, Hashable {
    let red: Double
    let green: Double
    let blue: Double

    var color: Color {
        Color(red: red, green: green, blue: blue)
    }
}

struct CommunicationCard: Codable, Identifiable, Hashable {
    let id: String
    let title: String
    let phrase: String
    let symbolName: String
    let emoji: String
    let category: CommunicationCategory
    let audioData: Data?
    let stickerData: Data?

    init(
        id: String,
        title: String,
        phrase: String,
        symbolName: String? = nil,
        emoji: String? = nil,
        category: CommunicationCategory,
        audioData: Data? = nil,
        stickerData: Data? = nil
    ) {
        self.id = id
        self.title = title
        self.phrase = phrase
        self.symbolName = symbolName ?? category.symbolName
        self.emoji = CommunicationEmojiLibrary.normalizedEmoji(
            emoji,
            fallback: CommunicationEmojiLibrary.suggestedEmoji(for: "\(title) \(phrase)") ?? category.defaultEmoji
        )
        self.category = category
        self.audioData = audioData
        self.stickerData = stickerData
    }

    var displayEmoji: String {
        CommunicationEmojiLibrary.normalizedEmoji(emoji, fallback: category.defaultEmoji)
    }

    var hasRecordedAudio: Bool {
        audioData != nil
    }

    var hasSticker: Bool {
        stickerData != nil
    }

    var isCustom: Bool {
        id.hasPrefix("custom-")
    }

    func replacingCategory(_ category: CommunicationCategory) -> CommunicationCard {
        CommunicationCard(
            id: id,
            title: title,
            phrase: phrase,
            symbolName: category.symbolName,
            emoji: emoji,
            category: category,
            audioData: audioData,
            stickerData: stickerData
        )
    }
}

struct CommunicationCardDraft {
    var title: String = ""
    var phrase: String = ""
    var category: CommunicationCategory = .needs
    var emoji: String = "💬"
    var audioData: Data?
    var stickerData: Data?
}

@Observable
final class CommunicationLibrary {
    var customCards: [CommunicationCard] = []
    var editedDefaultCards: [String: CommunicationCard] = [:]
    var hiddenDefaultCardIDs: Set<String> = []
    var customCategories: [CommunicationCategory] = []
    var editedDefaultCategories: [String: CommunicationCategory] = [:]

    @ObservationIgnored private let storage: UserDefaults

    init(storage: UserDefaults = .standard) {
        self.storage = storage
        loadStoredCards()
    }

    var categories: [CommunicationCategory] {
        CommunicationCategory.allCases.map { editedDefaultCategories[$0.id] ?? $0 } + customCategories
    }

    var allCards: [CommunicationCard] {
        Self.defaultCards.filter { hiddenDefaultCardIDs.contains($0.id) == false }.map { defaultCard in
            cardWithCurrentCategory(editedDefaultCards[defaultCard.id] ?? defaultCard)
        } + customCards.map(cardWithCurrentCategory)
    }

    func cards(in category: CommunicationCategory) -> [CommunicationCard] {
        allCards.filter { $0.category.id == category.id }
    }

    private func category(withID id: String) -> CommunicationCategory {
        categories.first { $0.id == id } ?? .core
    }

    private func cardWithCurrentCategory(_ card: CommunicationCard) -> CommunicationCard {
        card.replacingCategory(category(withID: card.category.id))
    }

    func addCustomCard(title: String, phrase: String, category: CommunicationCategory, emoji: String? = nil, audioData: Data? = nil, stickerData: Data? = nil) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPhrase = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedTitle.isEmpty == false, trimmedPhrase.isEmpty == false || audioData != nil else { return }

        customCards.append(
            CommunicationCard(
                id: "custom-\(UUID().uuidString)",
                title: trimmedTitle,
                phrase: trimmedPhrase,
                symbolName: category.symbolName,
                emoji: emoji,
                category: category,
                audioData: audioData,
                stickerData: stickerData
            )
        )
        saveStoredCards()
    }

    func addCustomCard(_ draft: CommunicationCardDraft) {
        addCustomCard(title: draft.title, phrase: draft.phrase, category: draft.category, emoji: draft.emoji, audioData: draft.audioData, stickerData: draft.stickerData)
    }

    func updateCard(_ card: CommunicationCard, with draft: CommunicationCardDraft) {
        let trimmedTitle = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPhrase = draft.phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedTitle.isEmpty == false, trimmedPhrase.isEmpty == false || draft.audioData != nil else { return }

        let updatedCard = CommunicationCard(
            id: card.id,
            title: trimmedTitle,
            phrase: trimmedPhrase,
            symbolName: draft.category.symbolName,
            emoji: draft.emoji,
            category: draft.category,
            audioData: draft.audioData,
            stickerData: draft.stickerData
        )

        if let customIndex = customCards.firstIndex(where: { $0.id == card.id }) {
            customCards[customIndex] = updatedCard
        } else if Self.defaultCards.contains(where: { $0.id == card.id }) {
            editedDefaultCards[card.id] = updatedCard
        }

        saveStoredCards()
    }

    func deleteCustomCard(_ card: CommunicationCard) {
        customCards.removeAll { $0.id == card.id }
        saveStoredCards()
    }

    func deleteCard(_ card: CommunicationCard) {
        if card.isCustom {
            customCards.removeAll { $0.id == card.id }
        } else if Self.defaultCards.contains(where: { $0.id == card.id }) {
            hiddenDefaultCardIDs.insert(card.id)
            editedDefaultCards.removeValue(forKey: card.id)
        }

        saveStoredCards()
    }

    func addCustomCategory(title: String, symbolName: String, defaultEmoji: String, tintComponents: ColorComponents) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSymbol = symbolName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedEmoji = defaultEmoji.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedTitle.isEmpty == false, trimmedSymbol.isEmpty == false else { return }

        customCategories.append(
            CommunicationCategory(
                id: "category-\(UUID().uuidString)",
                title: trimmedTitle,
                symbolName: trimmedSymbol,
                defaultEmoji: trimmedEmoji.isEmpty ? "💬" : trimmedEmoji,
                tintComponents: tintComponents
            )
        )
        saveStoredCards()
    }

    func updateCategory(_ category: CommunicationCategory, title: String, symbolName: String, defaultEmoji: String, tintComponents: ColorComponents) {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSymbol = symbolName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedEmoji = defaultEmoji.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedTitle.isEmpty == false, trimmedSymbol.isEmpty == false else { return }

        let updatedCategory = CommunicationCategory(
            id: category.id,
            title: trimmedTitle,
            symbolName: trimmedSymbol,
            defaultEmoji: trimmedEmoji.isEmpty ? "💬" : trimmedEmoji,
            tintComponents: tintComponents
        )

        if let customIndex = customCategories.firstIndex(where: { $0.id == category.id }) {
            customCategories[customIndex] = updatedCategory
        } else if CommunicationCategory.allCases.contains(where: { $0.id == category.id }) {
            editedDefaultCategories[category.id] = updatedCategory
        }

        customCards = customCards.map { card in
            guard card.category.id == category.id else { return card }
            return card.replacingCategory(updatedCategory)
        }

        editedDefaultCards = editedDefaultCards.mapValues { card in
            card.category.id == category.id ? card.replacingCategory(updatedCategory) : card
        }

        saveStoredCards()
    }

    func deleteCustomCategory(_ category: CommunicationCategory) {
        guard category.isBuiltIn == false else { return }

        customCategories.removeAll { $0.id == category.id }
        customCards = customCards.map { card in
            card.category.id == category.id ? card.replacingCategory(.core) : card
        }
        saveStoredCards()
    }

    private func loadStoredCards() {
        guard let data = storage.data(forKey: Self.storageKey),
              let storedLibrary = try? JSONDecoder().decode(StoredCommunicationLibrary.self, from: data) else {
            return
        }

        customCards = storedLibrary.customCards
        editedDefaultCards = storedLibrary.editedDefaultCards
        hiddenDefaultCardIDs = storedLibrary.hiddenDefaultCardIDs
        customCategories = storedLibrary.customCategories
        editedDefaultCategories = storedLibrary.editedDefaultCategories
    }

    private func saveStoredCards() {
        let storedLibrary = StoredCommunicationLibrary(
            customCards: customCards,
            editedDefaultCards: editedDefaultCards,
            hiddenDefaultCardIDs: hiddenDefaultCardIDs,
            customCategories: customCategories,
            editedDefaultCategories: editedDefaultCategories
        )

        guard let data = try? JSONEncoder().encode(storedLibrary) else { return }
        storage.set(data, forKey: Self.storageKey)
    }

    private static let storageKey = "TalkQuest.communicationLibrary.v1"

    private struct StoredCommunicationLibrary: Codable {
        var customCards: [CommunicationCard]
        var editedDefaultCards: [String: CommunicationCard]
        var hiddenDefaultCardIDs: Set<String>
        var customCategories: [CommunicationCategory]
        var editedDefaultCategories: [String: CommunicationCategory]

        init(
            customCards: [CommunicationCard],
            editedDefaultCards: [String: CommunicationCard],
            hiddenDefaultCardIDs: Set<String>,
            customCategories: [CommunicationCategory],
            editedDefaultCategories: [String: CommunicationCategory]
        ) {
            self.customCards = customCards
            self.editedDefaultCards = editedDefaultCards
            self.hiddenDefaultCardIDs = hiddenDefaultCardIDs
            self.customCategories = customCategories
            self.editedDefaultCategories = editedDefaultCategories
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            customCards = try container.decodeIfPresent([CommunicationCard].self, forKey: .customCards) ?? []
            editedDefaultCards = try container.decodeIfPresent([String: CommunicationCard].self, forKey: .editedDefaultCards) ?? [:]
            hiddenDefaultCardIDs = try container.decodeIfPresent(Set<String>.self, forKey: .hiddenDefaultCardIDs) ?? []
            customCategories = try container.decodeIfPresent([CommunicationCategory].self, forKey: .customCategories) ?? []
            editedDefaultCategories = try container.decodeIfPresent([String: CommunicationCategory].self, forKey: .editedDefaultCategories) ?? [:]
        }
    }

    static let defaultCards: [CommunicationCard] = [
        CommunicationCard(id: "i", title: "I", phrase: "I", symbolName: "person", emoji: "🙂", category: .core),
        CommunicationCard(id: "want", title: "Want", phrase: "want", symbolName: "hand.tap", emoji: "👉", category: .core),
        CommunicationCard(id: "need", title: "Need", phrase: "need", symbolName: "exclamationmark.circle", emoji: "❗", category: .core),
        CommunicationCard(id: "yes", title: "Yes", phrase: "yes", symbolName: "checkmark.circle", emoji: "👍", category: .core),
        CommunicationCard(id: "no", title: "No", phrase: "no", symbolName: "xmark.circle", emoji: "👎", category: .core),
        CommunicationCard(id: "please", title: "Please", phrase: "please", symbolName: "hands.sparkles", emoji: "🙏", category: .core),
        CommunicationCard(id: "water", title: "Water", phrase: "water", symbolName: "drop", emoji: "💧", category: .needs),
        CommunicationCard(id: "food", title: "Food", phrase: "food", symbolName: "fork.knife", emoji: "🍽️", category: .needs),
        CommunicationCard(id: "bathroom", title: "Bathroom", phrase: "bathroom", symbolName: "figure.stand", emoji: "🚽", category: .needs),
        CommunicationCard(id: "break", title: "Break", phrase: "a break", symbolName: "pause.circle", emoji: "⏸️", category: .needs),
        CommunicationCard(id: "help", title: "Help", phrase: "help", symbolName: "lifepreserver", emoji: "🆘", category: .needs),
        CommunicationCard(id: "quiet", title: "Quiet", phrase: "quiet", symbolName: "ear.badge.waveform", emoji: "🤫", category: .needs),
        CommunicationCard(id: "happy", title: "Happy", phrase: "happy", symbolName: "sun.max", emoji: "😊", category: .feelings),
        CommunicationCard(id: "sad", title: "Sad", phrase: "sad", symbolName: "cloud.rain", emoji: "😢", category: .feelings),
        CommunicationCard(id: "mad", title: "Mad", phrase: "mad", symbolName: "flame", emoji: "😡", category: .feelings),
        CommunicationCard(id: "scared", title: "Scared", phrase: "scared", symbolName: "bolt.shield", emoji: "😟", category: .feelings),
        CommunicationCard(id: "tired", title: "Tired", phrase: "tired", symbolName: "moon", emoji: "😴", category: .feelings),
        CommunicationCard(id: "sick", title: "Sick", phrase: "sick", symbolName: "cross.case", emoji: "🤒", category: .feelings),
        CommunicationCard(id: "mom", title: "Mom", phrase: "mom", symbolName: "person.crop.circle", emoji: "👩", category: .people),
        CommunicationCard(id: "dad", title: "Dad", phrase: "dad", symbolName: "person.crop.circle.fill", emoji: "👨", category: .people),
        CommunicationCard(id: "teacher", title: "Teacher", phrase: "teacher", symbolName: "graduationcap", emoji: "👩‍🏫", category: .people),
        CommunicationCard(id: "friend", title: "Friend", phrase: "friend", symbolName: "figure.2", emoji: "👋", category: .people),
        CommunicationCard(id: "play", title: "Play", phrase: "play", symbolName: "gamecontroller", emoji: "🎮", category: .actions),
        CommunicationCard(id: "stop", title: "Stop", phrase: "stop", symbolName: "hand.raised", emoji: "✋", category: .actions),
        CommunicationCard(id: "go", title: "Go", phrase: "go", symbolName: "arrow.forward.circle", emoji: "➡️", category: .actions),
        CommunicationCard(id: "look", title: "Look", phrase: "look", symbolName: "eye", emoji: "👀", category: .actions),
        CommunicationCard(id: "home", title: "Home", phrase: "home", symbolName: "house", emoji: "🏠", category: .places),
        CommunicationCard(id: "school", title: "School", phrase: "school", symbolName: "building.columns", emoji: "📚", category: .places),
        CommunicationCard(id: "outside", title: "Outside", phrase: "outside", symbolName: "tree", emoji: "🌳", category: .places),
        CommunicationCard(id: "car", title: "Car", phrase: "car", symbolName: "car", emoji: "🚗", category: .places)
    ]
}

enum CommunicationEmojiLibrary {
    struct Entry {
        let emoji: String
        let keywords: [String]
    }

    static let defaults = ["💬", "😊", "👋", "👍", "🙏", "🆘", "💧", "🍽️", "😴", "❤️", "🎮", "🏠"]

    static let entries: [Entry] = [
        Entry(emoji: "🚗", keywords: ["car", "drive", "vehicle", "ride", "travel"]),
        Entry(emoji: "🏠", keywords: ["home", "house", "room"]),
        Entry(emoji: "🍽️", keywords: ["food", "eat", "hungry", "meal", "dinner", "lunch"]),
        Entry(emoji: "💧", keywords: ["drink", "water", "thirsty"]),
        Entry(emoji: "😴", keywords: ["sleep", "bed", "nap", "tired", "rest"]),
        Entry(emoji: "🚽", keywords: ["bathroom", "potty", "toilet"]),
        Entry(emoji: "🆘", keywords: ["help", "emergency", "stuck"]),
        Entry(emoji: "🤫", keywords: ["quiet", "sound", "noise"]),
        Entry(emoji: "❤️", keywords: ["love", "heart", "like", "care"]),
        Entry(emoji: "😊", keywords: ["happy", "smile", "good", "great", "yes"]),
        Entry(emoji: "😢", keywords: ["sad", "cry", "upset", "hurt"]),
        Entry(emoji: "😡", keywords: ["angry", "mad", "frustrated"]),
        Entry(emoji: "🤒", keywords: ["sick", "medicine", "doctor", "health"]),
        Entry(emoji: "📚", keywords: ["school", "book", "study", "read", "learn"]),
        Entry(emoji: "🙏", keywords: ["thanks", "please", "grateful"]),
        Entry(emoji: "👋", keywords: ["hello", "hi", "bye", "friend", "wave"]),
        Entry(emoji: "👍", keywords: ["okay", "yes", "good", "approve"]),
        Entry(emoji: "👎", keywords: ["no", "bad", "dislike"]),
        Entry(emoji: "🎮", keywords: ["game", "play", "controller"]),
        Entry(emoji: "🌳", keywords: ["outside", "park", "tree"]),
        Entry(emoji: "🎵", keywords: ["music", "song", "listen"]),
        Entry(emoji: "🧸", keywords: ["toy", "comfort"]),
        Entry(emoji: "📞", keywords: ["call", "phone", "contact"])
    ]

    static func suggestions(for query: String) -> [String] {
        let normalized = query
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        guard normalized.isEmpty == false else {
            return defaults
        }

        let matches = entries.filter { entry in
            entry.keywords.contains { keyword in
                keyword.contains(normalized) || normalized.contains(keyword)
            }
        }

        let suggested = matches.map(\.emoji)
        return Array((suggested + defaults).removingDuplicates().prefix(12))
    }

    static func suggestedEmoji(for query: String) -> String? {
        suggestions(for: query).first
    }

    static func normalizedEmoji(_ emoji: String?, fallback: String) -> String {
        let trimmed = emoji?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? fallback : trimmed
    }
}

private extension Array where Element: Hashable {
    func removingDuplicates() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
