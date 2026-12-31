import Foundation
@testable import GazeCore

/// Small repeatable random source so noisy tests always give the same result.
struct SeededRandom: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// A face looking at a point on a 1200 x 750 screen.
func syntheticFace(
    lookingAt target: Vec2, openness: Double = 0.3, scale: Double = 60, tilt: Double = 0, noise: Vec2 = .zero
) -> FaceSample {
    let gaze = Vec2((600 - target.x) / 600 * 0.1, (375 - target.y) / 375 * 0.05) + noise
    func eye(at center: Vec2) -> EyeShape {
        func place(_ p: Vec2) -> Vec2 {
            center + scale * Vec2(p.x * cos(tilt) - p.y * sin(tilt), p.x * sin(tilt) + p.y * cos(tilt))
        }
        let half = openness / 2
        let outline = [
            Vec2(-0.5, 0), Vec2(-0.2, half), Vec2(0.2, half),
            Vec2(0.5, 0), Vec2(0.2, -half), Vec2(-0.2, -half),
        ]
        return EyeShape(outline: outline.map(place), pupil: place(gaze))
    }
    return FaceSample(
        time: 0, leftEye: eye(at: Vec2(860, 600)), rightEye: eye(at: Vec2(1060, 600)),
        nose: Vec2(0.5, 0.28), faceWidth: 0.2, yaw: 0, pitch: 0
    )
}
