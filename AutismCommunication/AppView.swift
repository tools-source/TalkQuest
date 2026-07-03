import CoreTransferable
import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum AppTab: String, CaseIterable, Identifiable {
    case board
    case matchAndSay
    case calmBubbles
    case caregiver

    var id: String { rawValue }

    @ViewBuilder
    var content: some View {
        switch self {
        case .board:
            CommunicationBoardView()
        case .matchAndSay:
            MatchAndSayView()
        case .calmBubbles:
            CalmBubblesView()
        case .caregiver:
            CaregiverView()
        }
    }

    var label: some View {
        switch self {
        case .board:
            Label("Board", systemImage: "square.grid.2x2")
        case .matchAndSay:
            Label("Match & Say", systemImage: "sparkle.magnifyingglass")
        case .calmBubbles:
            Label("Bubbles", systemImage: "bubbles.and.sparkles")
        case .caregiver:
            Label("Caregiver", systemImage: "slider.horizontal.3")
        }
    }
}

struct AppView: View {
    @Environment(CommunicationLibrary.self) private var library
    @Environment(CommunicationSettings.self) private var settings

    @State private var selectedTab: AppTab = .board
    @State private var newCardRequest: CardEditorRequest?

    var body: some View {
        TabView(selection: $selectedTab) {
            ForEach(AppTab.allCases) { tab in
                NavigationStack {
                    tab.content
                }
                .tabItem { tab.label }
                .tag(tab)
            }
        }
        .dropDestination(for: StickerImage.self) { stickers, _ in
            guard settings.isCardEditingAllowed, let sticker = stickers.first else { return false }
            newCardRequest = CardEditorRequest(
                initialDraft: CommunicationCardDraft(
                    category: library.categories.first ?? .needs,
                    stickerData: sticker.data
                )
            )
            selectedTab = .caregiver
            return true
        }
        .sheet(item: $newCardRequest) { request in
            NavigationStack {
                CommunicationCardEditorView(card: nil, initialDraft: request.initialDraft) { draft in
                    library.addCustomCard(draft)
                }
            }
        }
    }
}

struct CardEditorRequest: Identifiable {
    let id = UUID()
    let initialDraft: CommunicationCardDraft
}

struct StickerImage: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(importedContentType: .image) { data in
            guard let stickerData = StickerImageProcessor.croppedStickerData(from: data) else {
                throw CocoaError(.coderInvalidValue)
            }

            return StickerImage(data: stickerData)
        }
    }
}

enum StickerImageProcessor {
    static func croppedStickerData(from data: Data, maxPixelSize: CGFloat = 512) -> Data? {
        guard let image = UIImage(data: data) else { return nil }

        let shortestSide = min(image.size.width, image.size.height)
        guard shortestSide > 0 else { return nil }

        let cropOrigin = CGPoint(
            x: (image.size.width - shortestSide) / 2,
            y: (image.size.height - shortestSide) / 2
        )
        let scale = maxPixelSize / shortestSide
        let drawSize = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let drawOrigin = CGPoint(x: -cropOrigin.x * scale, y: -cropOrigin.y * scale)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false

        let renderer = UIGraphicsImageRenderer(size: CGSize(width: maxPixelSize, height: maxPixelSize), format: format)
        let croppedImage = renderer.image { _ in
            image.draw(in: CGRect(origin: drawOrigin, size: drawSize))
        }

        return croppedImage.pngData()
    }
}
