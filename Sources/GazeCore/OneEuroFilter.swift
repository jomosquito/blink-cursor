import Foundation

/// Smooths a moving point: strong smoothing when it is slow, little lag when it is fast.
/// See Casiez, Roussel and Vogel, "1€ Filter" (CHI 2012).
public struct OneEuroFilter: Sendable {
    private let minCutoff: Double
    private let beta: Double
    private var last: (time: Double, value: Vec2, speed: Vec2)?

    /// - Parameters:
    ///   - minCutoff: smoothing at rest, in Hz. Lower is steadier.
    ///   - beta: how quickly smoothing relaxes with speed.
    public init(minCutoff: Double, beta: Double) {
        self.minCutoff = minCutoff
        self.beta = beta
    }

    public mutating func filter(_ value: Vec2, at time: Double) -> Vec2 {
        guard let last, time > last.time else {
            if last == nil { last = (time, value, .zero) }
            return last!.value
        }
        let dt = time - last.time
        let speed = blend(last.speed, (value - last.value) / dt, cutoff: 1, dt: dt)
        let smoothed = blend(last.value, value, cutoff: minCutoff + beta * speed.length, dt: dt)
        self.last = (time, smoothed, speed)
        return smoothed
    }

    private func blend(_ old: Vec2, _ new: Vec2, cutoff: Double, dt: Double) -> Vec2 {
        let alpha = 1 / (1 + 1 / (2 * Double.pi * cutoff * dt))
        return old + alpha * (new - old)
    }
}
