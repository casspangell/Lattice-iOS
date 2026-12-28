import Foundation
import Observation
#if canImport(CoreMotion) && os(iOS)
import CoreMotion
#endif

/// Publishes a smoothed, normalized tilt value derived from the device's gravity vector.
///
/// `tilt.x` is the left/right tilt and `tilt.y` is the forward/back tilt, both roughly in -1...1.
/// The first reading is used as the "neutral" pose, so however the user naturally holds
/// the phone becomes the resting state of the background.
@MainActor
@Observable
final class MotionManager {
    /// Smoothed tilt, roughly in the range -1...1 on each axis.
    private(set) var tilt: SIMD2<Double> = .zero

    @ObservationIgnored private var baseline: SIMD2<Double>?

    /// Low-pass filter factor: lower values are smoother but less responsive.
    @ObservationIgnored private let smoothing = 0.08

    /// How far (in gravity units) the phone must tilt to reach full effect.
    @ObservationIgnored private let sensitivity = 0.45

    #if canImport(CoreMotion) && os(iOS)
    @ObservationIgnored private let manager = CMMotionManager()

    /// Device motion isn't available in the Simulator or in Previews.
    var isAvailable: Bool { manager.isDeviceMotionAvailable }

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 60.0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let gravity = motion?.gravity else { return }
            let reading = SIMD2(gravity.x, gravity.y)
            MainActor.assumeIsolated {
                self?.process(reading)
            }
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        baseline = nil
    }
    #else
    // Platforms without device motion (e.g. macOS) fall back to a simulated sway.
    var isAvailable: Bool { false }
    func start() {}
    func stop() {}
    #endif

    private func process(_ reading: SIMD2<Double>) {
        let neutral = baseline ?? reading
        baseline = neutral

        // Offset from the neutral pose, normalized and clamped to -1...1.
        let raw = (reading - neutral) / sensitivity
        let target = SIMD2(min(max(raw.x, -1), 1), min(max(raw.y, -1), 1))

        // Exponential smoothing so the colors glide rather than jitter.
        tilt += (target - tilt) * smoothing
    }
}
