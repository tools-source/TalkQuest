import CryptoKit
import Foundation
import LocalAuthentication
import Observation

@Observable
final class CommunicationSettings {
    var speaksOnTap = true {
        didSet { saveSettings() }
    }
    var hapticsEnabled = true {
        didSet { saveSettings() }
    }
    var soundEffectsEnabled = true {
        didSet { saveSettings() }
    }
    var largeCards = true {
        didSet { saveSettings() }
    }
    var gentleCelebrations = true {
        didSet { saveSettings() }
    }
    var matchPromptAudioData: Data? {
        didSet { saveSettings() }
    }
    var matchCelebrationAudioData: Data? {
        didSet { saveSettings() }
    }
    var cardEditingLocked = false {
        didSet { saveSettings() }
    }

    @ObservationIgnored private let storage: UserDefaults
    @ObservationIgnored private var caregiverPasswordHash: String?

    init(storage: UserDefaults = .standard) {
        self.storage = storage
        loadSettings()
    }

    var isCardEditingAllowed: Bool {
        cardEditingLocked == false
    }

    var hasCaregiverPassword: Bool {
        caregiverPasswordHash?.isEmpty == false
    }

    func setCaregiverPassword(_ password: String) {
        caregiverPasswordHash = Self.hash(password)
        saveSettings()
    }

    func validateCaregiverPassword(_ password: String) -> Bool {
        guard let caregiverPasswordHash else { return false }
        return caregiverPasswordHash == Self.hash(password)
    }

    func authenticateWithBiometrics(reason: String) async -> Bool {
        let context = LAContext()
        var error: NSError?

        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else {
            return false
        }

        do {
            return try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)
        } catch {
            return false
        }
    }

    private func loadSettings() {
        guard let data = storage.data(forKey: Self.storageKey),
              let storedSettings = try? JSONDecoder().decode(StoredSettings.self, from: data) else {
            return
        }

        speaksOnTap = storedSettings.speaksOnTap
        hapticsEnabled = storedSettings.hapticsEnabled
        soundEffectsEnabled = storedSettings.soundEffectsEnabled ?? true
        largeCards = storedSettings.largeCards
        gentleCelebrations = storedSettings.gentleCelebrations
        matchPromptAudioData = storedSettings.matchPromptAudioData
        matchCelebrationAudioData = storedSettings.matchCelebrationAudioData
        cardEditingLocked = storedSettings.cardEditingLocked
        caregiverPasswordHash = storedSettings.caregiverPasswordHash
    }

    private func saveSettings() {
        let storedSettings = StoredSettings(
            speaksOnTap: speaksOnTap,
            hapticsEnabled: hapticsEnabled,
            soundEffectsEnabled: soundEffectsEnabled,
            largeCards: largeCards,
            gentleCelebrations: gentleCelebrations,
            matchPromptAudioData: matchPromptAudioData,
            matchCelebrationAudioData: matchCelebrationAudioData,
            cardEditingLocked: cardEditingLocked,
            caregiverPasswordHash: caregiverPasswordHash
        )

        guard let data = try? JSONEncoder().encode(storedSettings) else { return }
        storage.set(data, forKey: Self.storageKey)
    }

    private static func hash(_ password: String) -> String {
        let digest = SHA256.hash(data: Data(password.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static let storageKey = "TalkQuest.communicationSettings.v1"

    private struct StoredSettings: Codable {
        var speaksOnTap: Bool
        var hapticsEnabled: Bool
        var soundEffectsEnabled: Bool?
        var largeCards: Bool
        var gentleCelebrations: Bool
        var matchPromptAudioData: Data?
        var matchCelebrationAudioData: Data?
        var cardEditingLocked: Bool
        var caregiverPasswordHash: String?
    }
}
