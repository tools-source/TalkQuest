import SwiftUI

@main
struct AutismCommunicationApp: App {
    @State private var settings = CommunicationSettings()
    @State private var library = CommunicationLibrary()
    @State private var speechService = SpeechService()

    var body: some Scene {
        WindowGroup {
            AppView()
                .environment(settings)
                .environment(library)
                .environment(speechService)
        }
    }
}
