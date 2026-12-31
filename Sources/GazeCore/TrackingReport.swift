/// Measured quality of gaze and blink tracking, compared with the pass criteria in docs/PLAN.md.
public struct TrackingReport: Sendable {
    /// How well one check dot was tracked, in centimeters on the screen.
    public struct Check: Sendable {
        /// Distance from the dot to the median gaze point.
        public var error: Double
        /// Median distance of single frames from that gaze point.
        public var jitter: Double

        /// Nil when there are no gaze points.
        public init?(target: Vec2, gaze: [Vec2], centimetersPerPoint: Double) {
            guard let x = percentile(gaze.map(\.x), 0.5), let y = percentile(gaze.map(\.y), 0.5) else { return nil }
            let middle = Vec2(x, y)
            error = (middle - target).length * centimetersPerPoint
            jitter = percentile(gaze.map { ($0 - middle).length }, 0.5)! * centimetersPerPoint
        }
    }

    public var framesPerSecond: Double
    public var checks: [Check]
    /// Median error over the check dots, in centimeters.
    public var typicalError: Double
    public var typicalJitter: Double
    /// Lid opening with eyes open: middle and lowest 5%.
    public var openMiddle: Double
    public var openLow: Double
    /// Lid opening with eyes closed: middle and highest 5%.
    public var closedMiddle: Double
    public var closedHigh: Double
    /// Share of frames with closed eyes in which the face was still found.
    public var faceSeenWhileClosed: Double

    /// - Parameter closed: lid opening in each frame with eyes closed, nil where no face was found.
    ///
    /// Returns nil when there is nothing to report on.
    public init?(framesPerSecond: Double, checks: [Check], open: [Double], closed: [Double?]) {
        let closedSeen = closed.compactMap { $0 }
        guard let typicalError = percentile(checks.map(\.error), 0.5),
              let typicalJitter = percentile(checks.map(\.jitter), 0.5),
              let openMiddle = percentile(open, 0.5), let openLow = percentile(open, 0.05),
              let closedMiddle = percentile(closedSeen, 0.5), let closedHigh = percentile(closedSeen, 0.95)
        else { return nil }
        self.framesPerSecond = framesPerSecond
        self.checks = checks
        self.typicalError = typicalError
        self.typicalJitter = typicalJitter
        self.openMiddle = openMiddle
        self.openLow = openLow
        self.closedMiddle = closedMiddle
        self.closedHigh = closedHigh
        faceSeenWhileClosed = Double(closedSeen.count) / Double(closed.count)
    }

    public var speedPasses: Bool { framesPerSecond >= 20 }
    public var gazePasses: Bool { typicalError < 2.5 }
    public var blinkPasses: Bool {
        closedHigh < openLow && closedMiddle < 0.7 * openMiddle && faceSeenWhileClosed >= 0.8
    }
}

/// Drops frames caught in a natural blink, where the pupil is hidden.
public func withoutBlinks(_ faces: [FaceSample]) -> [FaceSample] {
    guard let usual = percentile(faces.compactMap(\.openness), 0.5) else { return [] }
    return faces.filter { ($0.openness ?? 0) > 0.7 * usual }
}

/// The value below which the given fraction of values lies. Nil for no values.
func percentile(_ values: [Double], _ fraction: Double) -> Double? {
    guard !values.isEmpty else { return nil }
    return values.sorted()[Int((Double(values.count - 1) * fraction).rounded())]
}
