import Testing
@testable import GazeCore

private let goodCheck = TrackingReport.Check(
    target: Vec2(100, 100), gaze: [Vec2(130, 140), Vec2(130, 140), Vec2(130, 150)], centimetersPerPoint: 0.02
)!

private func report(fps: Double = 30, open: [Double] = [0.3, 0.31, 0.29], closed: [Double?]) -> TrackingReport? {
    TrackingReport(framesPerSecond: fps, checks: [goodCheck], open: open, closed: closed)
}

@Test func checkMeasuresDistanceOnScreen() {
    #expect(abs(goodCheck.error - 1.0) < 0.0001)
    #expect(goodCheck.jitter == 0)
}

@Test func clearlySeparateBlinksPass() throws {
    let result = try #require(report(closed: [0.1, 0.12, 0.11, 0.1]))
    #expect(result.speedPasses && result.gazePasses && result.blinkPasses)
}

@Test func overlappingOrUnseenBlinksFail() throws {
    #expect(try !#require(report(closed: [0.1, 0.1, 0.3])).blinkPasses)
    #expect(try !#require(report(closed: [0.1, nil, nil, 0.1])).blinkPasses)
    #expect(report(closed: [nil, nil]) == nil)
}

@Test func naturalBlinksAreLeftOutOfCalibration() {
    let faces = [0.3, 0.31, 0.1, 0.29, 0.3].map { syntheticFace(lookingAt: .zero, openness: $0) }
    #expect(withoutBlinks(faces).count == 4)
    #expect(withoutBlinks([]).isEmpty)
}
