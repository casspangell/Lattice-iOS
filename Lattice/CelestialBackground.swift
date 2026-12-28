import SwiftUI

/// A full-screen, animated nebula that morphs as the phone tilts.
///
/// A 4×4 `MeshGradient` forms the nebula: its interior vertices drift with the tilt
/// (and a slow ambient "breathing" motion), and each vertex blends between a deep-space
/// palette and a glowing nebula palette depending on which way the phone is tilted.
/// A parallax star field sits on top for depth.
struct CelestialBackground: View {
    @State private var motion = MotionManager()

    var body: some View {
        TimelineView(.animation) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            let tilt = currentTilt(time: time)

            ZStack {
                MeshGradient(
                    width: 4,
                    height: 4,
                    points: Self.meshPoints(tilt: tilt, time: time),
                    colors: Self.meshColors(tilt: tilt),
                    smoothsColors: true
                )

                StarField(tilt: tilt, time: time)
                    .blendMode(.screen)
            }
        }
        .ignoresSafeArea()
        .onAppear { motion.start() }
        .onDisappear { motion.stop() }
    }

    /// Uses real tilt on device; falls back to a gentle simulated sway in the Simulator/Previews.
    private func currentTilt(time: Double) -> SIMD2<Double> {
        guard motion.isAvailable else {
            return SIMD2(sin(time * 0.35), cos(time * 0.27)) * 0.7
        }
        return motion.tilt
    }

    // MARK: - Mesh geometry

    private static let gridSize = 4

    /// Builds the vertex positions. Corners stay pinned and edge vertices only slide along
    /// their edge, so the gradient always covers the whole screen.
    private static func meshPoints(tilt: SIMD2<Double>, time: Double) -> [SIMD2<Float>] {
        var points: [SIMD2<Float>] = []
        let last = gridSize - 1

        for row in 0..<gridSize {
            for column in 0..<gridSize {
                var x = Double(column) / Double(last)
                var y = Double(row) / Double(last)
                let phase = Double(row * gridSize + column)

                // Slow ambient drift so the nebula is alive even when the phone is still.
                let driftX = sin(time * 0.5 + phase * 1.3) * 0.035
                let driftY = cos(time * 0.4 + phase * 0.9) * 0.035

                // Tilt pulls the mesh toward the direction the phone leans.
                let pullX = tilt.x * 0.22
                let pullY = tilt.y * 0.22

                let isHorizontalEdge = column == 0 || column == last
                let isVerticalEdge = row == 0 || row == last

                if !isHorizontalEdge { x += pullX + driftX }
                if !isVerticalEdge { y += pullY + driftY }

                points.append(SIMD2(Float(min(max(x, 0), 1)), Float(min(max(y, 0), 1))))
            }
        }
        return points
    }

    // MARK: - Colors

    /// Dark, quiet tones of deep space.
    private static let deepSpace: [Color] = [
        Color(red: 0.01, green: 0.01, blue: 0.06), Color(red: 0.04, green: 0.02, blue: 0.14),
        Color(red: 0.06, green: 0.03, blue: 0.18), Color(red: 0.01, green: 0.02, blue: 0.08),

        Color(red: 0.05, green: 0.03, blue: 0.20), Color(red: 0.16, green: 0.06, blue: 0.36),
        Color(red: 0.08, green: 0.10, blue: 0.34), Color(red: 0.03, green: 0.04, blue: 0.16),

        Color(red: 0.03, green: 0.05, blue: 0.18), Color(red: 0.10, green: 0.12, blue: 0.40),
        Color(red: 0.22, green: 0.06, blue: 0.34), Color(red: 0.06, green: 0.02, blue: 0.16),

        Color(red: 0.01, green: 0.02, blue: 0.07), Color(red: 0.03, green: 0.03, blue: 0.12),
        Color(red: 0.05, green: 0.02, blue: 0.13), Color(red: 0.01, green: 0.01, blue: 0.05),
    ]

    /// Luminous nebula and aurora tones revealed by tilting.
    private static let nebula: [Color] = [
        Color(red: 0.10, green: 0.05, blue: 0.30), Color(red: 0.45, green: 0.15, blue: 0.70),
        Color(red: 0.85, green: 0.30, blue: 0.65), Color(red: 0.20, green: 0.10, blue: 0.45),

        Color(red: 0.10, green: 0.55, blue: 0.80), Color(red: 0.95, green: 0.45, blue: 0.75),
        Color(red: 0.55, green: 0.35, blue: 0.95), Color(red: 0.98, green: 0.70, blue: 0.45),

        Color(red: 0.05, green: 0.70, blue: 0.75), Color(red: 0.35, green: 0.60, blue: 0.98),
        Color(red: 0.90, green: 0.25, blue: 0.55), Color(red: 0.40, green: 0.20, blue: 0.80),

        Color(red: 0.05, green: 0.25, blue: 0.45), Color(red: 0.15, green: 0.45, blue: 0.70),
        Color(red: 0.35, green: 0.12, blue: 0.50), Color(red: 0.08, green: 0.05, blue: 0.25),
    ]

    /// Each vertex glows brighter the more the phone tilts toward it, so light seems to
    /// pour across the screen in the direction of the tilt.
    private static func meshColors(tilt: SIMD2<Double>) -> [Color] {
        let last = Double(gridSize - 1)
        let tiltAmount = min(sqrt(tilt.x * tilt.x + tilt.y * tilt.y), 1)

        return (0..<(gridSize * gridSize)).map { index in
            let column = Double(index % gridSize)
            let row = Double(index / gridSize)

            // Vertex direction from the screen center, in -1...1.
            let direction = SIMD2(column / last * 2 - 1, row / last * 2 - 1)
            let alignment = (direction.x * tilt.x + direction.y * tilt.y) / 2

            // A baseline glow keeps some color at rest; alignment brightens the leaning side.
            let amount = min(max(0.3 + alignment * 0.9 + tiltAmount * 0.15, 0), 1)
            return deepSpace[index].mix(with: nebula[index], by: amount)
        }
    }
}

// MARK: - Star field

/// Twinkling stars at several depths; nearer stars shift farther with tilt for parallax.
private struct StarField: View {
    let tilt: SIMD2<Double>
    let time: Double

    private struct Star {
        let position: CGPoint   // Normalized 0...1
        let size: Double
        let depth: Double       // 0 (far) ... 1 (near)
        let twinkleSpeed: Double
        let phase: Double
    }

    /// Generated once with a fixed seed so the constellation stays stable between frames.
    private static let stars: [Star] = {
        var generator = SeededGenerator(seed: 0xC0FFEE)
        return (0..<140).map { _ in
            let depth = Double.random(in: 0...1, using: &generator)
            return Star(
                position: CGPoint(
                    x: Double.random(in: -0.1...1.1, using: &generator),
                    y: Double.random(in: -0.1...1.1, using: &generator)
                ),
                size: 0.6 + depth * 2.2,
                depth: depth,
                twinkleSpeed: Double.random(in: 0.5...2.5, using: &generator),
                phase: Double.random(in: 0...(2 * .pi), using: &generator)
            )
        }
    }()

    var body: some View {
        Canvas { context, size in
            for star in Self.stars {
                let parallax = 12 + star.depth * 40
                let point = CGPoint(
                    x: star.position.x * size.width - tilt.x * parallax,
                    y: star.position.y * size.height - tilt.y * parallax
                )
                let twinkle = 0.55 + 0.45 * sin(time * star.twinkleSpeed + star.phase)
                let rect = CGRect(
                    x: point.x - star.size / 2,
                    y: point.y - star.size / 2,
                    width: star.size,
                    height: star.size
                )
                context.opacity = twinkle * (0.4 + star.depth * 0.6)
                context.fill(Path(ellipseIn: rect), with: .color(.white))
            }
        }
        .allowsHitTesting(false)
    }
}

/// Small deterministic random number generator (SplitMix64).
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

#Preview {
    CelestialBackground()
}
