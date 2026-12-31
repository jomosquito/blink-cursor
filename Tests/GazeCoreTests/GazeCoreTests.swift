import Testing
@testable import GazeCore

private let dots = [100.0, 600, 1100].flatMap { x in [75.0, 375, 675].map { Vec2(x, $0) } }

private func noisySamples() -> [(face: FaceSample, target: Vec2)] {
    var random = SeededRandom(state: 1)
    return dots.flatMap { dot in
        (0..<20).map { _ in
            let noise = Vec2(.random(in: -0.005...0.005, using: &random), .random(in: -0.0025...0.0025, using: &random))
            return (syntheticFace(lookingAt: dot, noise: noise), dot)
        }
    }
}

@Test func calibrationRecoversGazeBetweenDotsFromNoisyData() throws {
    let calibration = try #require(Calibration(samples: noisySamples()))
    for target in [Vec2(350, 225), Vec2(850, 525), Vec2(600, 375), Vec2(200, 600)] {
        let gaze = try #require(calibration.gaze(for: syntheticFace(lookingAt: target)))
        #expect((gaze - target).length < 25, "looked at \(target), got \(gaze)")
    }
}

@Test func headMovementUnseenInCalibrationDoesNotThrowGazeAcrossTheScreen() throws {
    let calibration = try #require(Calibration(samples: noisySamples()))
    var face = syntheticFace(lookingAt: Vec2(600, 375))
    face.nose.x += 0.02
    face.yaw += 0.05
    let gaze = try #require(calibration.gaze(for: face))
    #expect((gaze - Vec2(600, 375)).length < 50)
}

@Test func calibrationNeedsEnoughSamples() {
    #expect(Calibration(samples: []) == nil)
    #expect(Calibration(samples: [(syntheticFace(lookingAt: .zero), .zero)]) == nil)
}

@Test func opennessIgnoresDistanceAndHeadTilt() throws {
    let near = try #require(syntheticFace(lookingAt: .zero, openness: 0.3, scale: 90, tilt: 0.2).openness)
    let far = try #require(syntheticFace(lookingAt: .zero, openness: 0.3, scale: 40).openness)
    #expect(abs(near - 0.3) < 0.001)
    #expect(abs(far - 0.3) < 0.001)
}

@Test func missingEyeOutlineGivesNoMeasurement() {
    var face = syntheticFace(lookingAt: .zero)
    face.leftEye.outline = []
    #expect(face.openness == nil)
    #expect(face.gazeFeatures == nil)
}

@Test func filterSteadiesJitterAndStillReachesANewTarget() {
    var filter = OneEuroFilter(minCutoff: 1, beta: 0.005)
    var time = 0.0
    var output = Vec2.zero
    for i in 0..<60 {
        time += 1.0 / 30
        output = filter.filter(Vec2(i.isMultiple(of: 2) ? 510 : 490, 300), at: time)
    }
    #expect(abs(output.x - 500) < 6)
    for _ in 0..<30 {
        time += 1.0 / 30
        output = filter.filter(Vec2(1000, 300), at: time)
    }
    #expect(abs(output.x - 1000) < 10)
}
