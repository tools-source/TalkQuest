import Observation
import SwiftUI
import UIKit

struct CalmBubblesView: View {
    @Environment(CommunicationSettings.self) private var settings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var model = CalmBubblesModel()
    @State private var popSound = PopSoundPlayer()

    private static let palette: [Color] = [
        Color(red: 0.45, green: 0.72, blue: 0.86),
        Color(red: 0.55, green: 0.78, blue: 0.71),
        Color(red: 0.68, green: 0.64, blue: 0.86),
        Color(red: 0.42, green: 0.66, blue: 0.74),
        Color(red: 0.85, green: 0.71, blue: 0.79)
    ]

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval: 1.0 / 40.0)) { timeline in
                Canvas { context, size in
                    let time = timeline.date.timeIntervalSince(model.referenceDate)

                    for shape in model.shapes {
                        if let popTime = shape.popTime,
                           let popPosition = shape.popPosition,
                           time - popTime < CalmBubblesModel.popDuration {
                            drawPop(for: shape, at: popPosition, progress: (time - popTime) / CalmBubblesModel.popDuration, in: &context)
                            continue
                        }

                        guard let position = model.position(of: shape, at: time, in: size, reduceMotion: reduceMotion) else { continue }
                        draw(shape, at: position, time: time, in: &context)
                    }
                }
            }
            .contentShape(Rectangle())
            .gesture(
                SpatialTapGesture().onEnded { value in
                    pop(near: value.location, in: proxy.size)
                }
            )
            .onDisappear {
                popSound.stop()
            }
        }
        .background(alignment: .center) {
            LinearGradient(colors: backgroundColors, startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
        .overlay(alignment: .top) {
            header
        }
        .navigationTitle("Calm Bubbles")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Floating pond with \(model.popCount) shapes popped")
        .accessibilityHint("Tap anywhere near a bubble, star, or heart to pop it")
        .accessibilityAddTraits(.allowsDirectInteraction)
    }

    private func pop(near location: CGPoint, in size: CGSize) {
        guard let poppedKind = model.pop(near: location, in: size, reduceMotion: reduceMotion) else { return }

        if settings.soundEffectsEnabled {
            popSound.playPop(pitch: poppedKind.popPitch)
        }

        if settings.hapticsEnabled {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            Text("Tap to pop")
                .font(.headline)
                .foregroundStyle(.secondary)

            if model.popCount > 0 {
                Text("🫧 \(model.popCount)")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
                    .animation(.spring(duration: 0.35), value: model.popCount)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(.thinMaterial, in: Capsule())
        .padding(.top, 8)
    }

    private var backgroundColors: [Color] {
        colorScheme == .dark
            ? [Color(red: 0.07, green: 0.13, blue: 0.22), Color(red: 0.10, green: 0.19, blue: 0.28)]
            : [Color(red: 0.87, green: 0.94, blue: 0.98), Color(red: 0.80, green: 0.91, blue: 0.93)]
    }

    // MARK: - Drawing

    private func draw(_ shape: FloatingShape, at position: CGPoint, time: Double, in context: inout GraphicsContext) {
        let color = Self.palette[shape.paletteIndex % Self.palette.count]
        let rotation: CGFloat = reduceMotion ? 0 : CGFloat(sin(time * 0.4 + shape.seed)) * 0.35

        switch shape.kind {
        case .bubble:
            drawBubble(size: shape.size, at: position, color: color, in: &context)
        case .star:
            let path = Self.starPath(center: position, radius: shape.size / 2, rotation: rotation)
            drawSolidShape(path, size: shape.size, at: position, color: color, in: &context)
        case .heart:
            let path = Self.heartPath(center: position, size: shape.size)
            drawSolidShape(path, size: shape.size, at: position, color: color, in: &context)
        }
    }

    private func drawBubble(size: CGFloat, at position: CGPoint, color: Color, in context: inout GraphicsContext) {
        let rect = CGRect(
            x: position.x - size / 2,
            y: position.y - size / 2,
            width: size,
            height: size
        )

        context.fill(
            Path(ellipseIn: rect),
            with: .radialGradient(
                Gradient(colors: [color.opacity(0.22), color.opacity(0.55)]),
                center: position,
                startRadius: 0,
                endRadius: size / 2
            )
        )
        context.stroke(Path(ellipseIn: rect), with: .color(color.opacity(0.55)), lineWidth: 1.5)

        let highlight = CGRect(
            x: position.x - size * 0.24,
            y: position.y - size * 0.32,
            width: size * 0.2,
            height: size * 0.13
        )
        context.fill(Path(ellipseIn: highlight), with: .color(.white.opacity(0.5)))
    }

    private func drawSolidShape(_ path: Path, size: CGFloat, at position: CGPoint, color: Color, in context: inout GraphicsContext) {
        context.fill(
            path,
            with: .radialGradient(
                Gradient(colors: [color.opacity(0.45), color.opacity(0.72)]),
                center: position,
                startRadius: 0,
                endRadius: size / 2
            )
        )
        context.stroke(path, with: .color(color.opacity(0.65)), lineWidth: 1.5)

        let highlight = CGRect(
            x: position.x - size * 0.12,
            y: position.y - size * 0.2,
            width: size * 0.14,
            height: size * 0.1
        )
        context.fill(Path(ellipseIn: highlight), with: .color(.white.opacity(0.45)))
    }

    private func drawPop(for shape: FloatingShape, at position: CGPoint, progress: Double, in context: inout GraphicsContext) {
        let radius = shape.size / 2 + CGFloat(progress) * 22
        let rect = CGRect(x: position.x - radius, y: position.y - radius, width: radius * 2, height: radius * 2)
        let color = Self.palette[shape.paletteIndex % Self.palette.count]

        context.stroke(Path(ellipseIn: rect), with: .color(color.opacity(0.7 * (1 - progress))), lineWidth: 3)

        guard shape.kind != .bubble else { return }

        for sparkle in 0..<6 {
            let angle = Double(sparkle) / 6 * 2 * .pi + shape.seed
            let distance = shape.size / 2 + CGFloat(progress) * 34
            let center = CGPoint(
                x: position.x + cos(angle) * distance,
                y: position.y + sin(angle) * distance
            )
            let dotSize = 5 * (1 - CGFloat(progress))
            let dotRect = CGRect(x: center.x - dotSize / 2, y: center.y - dotSize / 2, width: dotSize, height: dotSize)
            context.fill(Path(ellipseIn: dotRect), with: .color(color.opacity(0.8 * (1 - progress))))
        }
    }

    private static func starPath(center: CGPoint, radius: CGFloat, rotation: CGFloat) -> Path {
        var path = Path()
        let innerRadius = radius * 0.45

        for index in 0..<10 {
            let angle = rotation - .pi / 2 + CGFloat(index) * .pi / 5
            let pointRadius = index.isMultiple(of: 2) ? radius : innerRadius
            let point = CGPoint(
                x: center.x + cos(angle) * pointRadius,
                y: center.y + sin(angle) * pointRadius
            )

            if index == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }

        path.closeSubpath()
        return path
    }

    private static func heartPath(center: CGPoint, size: CGFloat) -> Path {
        let width = size
        let height = size * 0.92
        let origin = CGPoint(x: center.x - width / 2, y: center.y - height / 2)

        var path = Path()
        path.move(to: CGPoint(x: origin.x + width / 2, y: origin.y + height))
        path.addCurve(
            to: CGPoint(x: origin.x, y: origin.y + height / 4),
            control1: CGPoint(x: origin.x + width * 0.5 - width * 0.55, y: origin.y + height * 0.75),
            control2: CGPoint(x: origin.x, y: origin.y + height / 2)
        )
        path.addArc(
            center: CGPoint(x: origin.x + width / 4, y: origin.y + height / 4),
            radius: width / 4,
            startAngle: .degrees(180),
            endAngle: .degrees(0),
            clockwise: false
        )
        path.addArc(
            center: CGPoint(x: origin.x + width * 3 / 4, y: origin.y + height / 4),
            radius: width / 4,
            startAngle: .degrees(180),
            endAngle: .degrees(0),
            clockwise: false
        )
        path.addCurve(
            to: CGPoint(x: origin.x + width / 2, y: origin.y + height),
            control1: CGPoint(x: origin.x + width, y: origin.y + height / 2),
            control2: CGPoint(x: origin.x + width * 0.5 + width * 0.55, y: origin.y + height * 0.75)
        )
        path.closeSubpath()
        return path
    }
}

// MARK: - Model

/// Holds the pond simulation in a reference type so the Canvas, which redraws on
/// timeline ticks rather than view updates, always reads current state.
@Observable
private final class CalmBubblesModel {
    static let popDuration: Double = 0.5
    private static let shapeCount = 10
    private static let paletteCount = 5

    private(set) var shapes: [FloatingShape]
    private(set) var popCount = 0
    let referenceDate = Date()

    init() {
        let startingKinds: [FloatingShapeKind] = [
            .bubble, .star, .bubble, .heart, .bubble,
            .star, .bubble, .heart, .bubble, .star
        ]

        shapes = (0..<Self.shapeCount).map { index in
            FloatingShape(
                id: index,
                kind: startingKinds[index % startingKinds.count],
                seed: Double.random(in: 0...1000),
                size: CGFloat.random(in: 54...110),
                speed: Double.random(in: 26...46),
                paletteIndex: index % Self.paletteCount,
                startTime: Double(index) * 0.45
            )
        }
    }

    func position(of shape: FloatingShape, at time: Double, in size: CGSize, reduceMotion: Bool) -> CGPoint? {
        let elapsed = time - shape.startTime
        guard elapsed >= 0, size.height > 0 else { return nil }

        let speed = reduceMotion ? shape.speed * 0.5 : shape.speed
        let travel = Double(size.height + shape.size * 2)
        let distance = (elapsed * speed).truncatingRemainder(dividingBy: travel)
        let loop = (elapsed * speed / travel).rounded(.down)

        let laneSeed = Self.unitHash(shape.seed + loop * 17.23)
        let baseX = shape.size / 2 + CGFloat(laneSeed) * max(1, size.width - shape.size)
        let sway: CGFloat = reduceMotion ? 0 : CGFloat(sin(time * 0.7 + shape.seed)) * 14

        return CGPoint(
            x: baseX + sway,
            y: size.height + shape.size - CGFloat(distance)
        )
    }

    func pop(near location: CGPoint, in size: CGSize, reduceMotion: Bool) -> FloatingShapeKind? {
        let time = Date().timeIntervalSince(referenceDate)
        var best: (index: Int, distance: CGFloat, position: CGPoint)?

        for (index, shape) in shapes.enumerated() {
            guard shape.isPopping(at: time, duration: Self.popDuration) == false,
                  let position = position(of: shape, at: time, in: size, reduceMotion: reduceMotion) else { continue }

            let distance = hypot(position.x - location.x, position.y - location.y)
            let generousRadius = shape.size / 2 + 26
            if distance <= generousRadius, distance < (best?.distance ?? .infinity) {
                best = (index, distance, position)
            }
        }

        guard let best else { return nil }

        var shape = shapes[best.index]
        let poppedKind = shape.kind
        shape.popTime = time
        shape.popPosition = best.position
        shape.startTime = time + Double.random(in: 0.7...1.8)
        shape.seed = Double.random(in: 0...1000)
        shape.size = CGFloat.random(in: 54...110)
        shape.speed = Double.random(in: 26...46)
        shape.paletteIndex = Int.random(in: 0..<Self.paletteCount)
        shape.kind = FloatingShapeKind.randomWeighted()
        shapes[best.index] = shape

        popCount += 1
        return poppedKind
    }

    private static func unitHash(_ value: Double) -> Double {
        abs(sin(value * 12.9898) * 43758.5453).truncatingRemainder(dividingBy: 1)
    }
}

private enum FloatingShapeKind: CaseIterable {
    case bubble
    case star
    case heart

    var popPitch: Double {
        switch self {
        case .bubble: 1.0
        case .star: 1.4
        case .heart: 0.75
        }
    }

    static func randomWeighted() -> FloatingShapeKind {
        let roll = Double.random(in: 0..<1)
        if roll < 0.5 { return .bubble }
        if roll < 0.8 { return .star }
        return .heart
    }
}

private struct FloatingShape: Identifiable {
    let id: Int
    var kind: FloatingShapeKind
    var seed: Double
    var size: CGFloat
    var speed: Double
    var paletteIndex: Int
    var startTime: Double
    var popTime: Double?
    var popPosition: CGPoint?

    func isPopping(at time: Double, duration: Double) -> Bool {
        guard let popTime else { return false }
        return time - popTime < duration
    }
}

#Preview {
    NavigationStack {
        CalmBubblesView()
            .environment(CommunicationSettings())
    }
}
