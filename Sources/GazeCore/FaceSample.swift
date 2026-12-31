/// A 2D point or vector. Image points are in pixels, screen points in display points.
public typealias Vec2 = SIMD2<Double>

extension SIMD2<Double> {
    public var length: Double { (x * x + y * y).squareRoot() }

    func dot(_ other: Vec2) -> Double { x * other.x + y * other.y }
}

/// One eye as seen by the camera.
public struct EyeShape: Sendable {
    public var outline: [Vec2]
    public var pupil: Vec2

    public init(outline: [Vec2], pupil: Vec2) {
        self.outline = outline
        self.pupil = pupil
    }

    /// Pupil position and lid opening relative to the eye corners, in eye widths,
    /// so they do not change with distance to the camera or with head tilt.
    /// Nil when the outline is degenerate.
    var measured: (pupil: Vec2, openness: Double)? {
        guard let left = outline.min(by: { $0.x < $1.x }),
              let right = outline.max(by: { $0.x < $1.x }) else { return nil }
        let width = (right - left).length
        guard width > 0 else { return nil }
        let along = (right - left) / width
        let across = Vec2(-along.y, along.x)
        let offset = pupil - (left + right) / 2
        let heights = outline.map { ($0 - left).dot(across) }
        return (
            Vec2(offset.dot(along), offset.dot(across)) / width,
            (heights.max()! - heights.min()!) / width
        )
    }
}

/// Everything measured about the face in one camera frame.
public struct FaceSample: Sendable {
    /// Capture time in seconds.
    public var time: Double
    public var leftEye: EyeShape
    public var rightEye: EyeShape
    /// Nose position and face width as fractions of the image width.
    public var nose: Vec2
    public var faceWidth: Double
    /// Head angles in radians.
    public var yaw: Double
    public var pitch: Double

    public init(
        time: Double, leftEye: EyeShape, rightEye: EyeShape,
        nose: Vec2, faceWidth: Double, yaw: Double, pitch: Double
    ) {
        self.time = time
        self.leftEye = leftEye
        self.rightEye = rightEye
        self.nose = nose
        self.faceWidth = faceWidth
        self.yaw = yaw
        self.pitch = pitch
    }

    /// Mean lid opening of both eyes, in eye widths. Nil when an eye cannot be measured.
    public var openness: Double? {
        guard let left = leftEye.measured, let right = rightEye.measured else { return nil }
        return (left.openness + right.openness) / 2
    }

    /// Inputs to the gaze regression. The first entry is the bias.
    ///
    /// Each value is divided by a fixed, typical range instead of its spread during calibration.
    /// People hold their head nearly still while calibrating, so scaling by the measured spread
    /// would turn head-position noise into large cursor errors.
    var gazeFeatures: [Double]? {
        guard let left = leftEye.measured, let right = rightEye.measured else { return nil }
        let pupil = (left.pupil + right.pupil) / 2
        let x = pupil.x / 0.1
        let y = pupil.y / 0.05
        let lid = (left.openness + right.openness) / 2 / 0.1
        return [
            1, x, y, lid, x * x, y * y, x * y,
            yaw / 0.2, pitch / 0.2,
            nose.x / 0.1, nose.y / 0.1, faceWidth / 0.1,
        ]
    }
}
