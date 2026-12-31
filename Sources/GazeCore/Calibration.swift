/// Maps face measurements to a screen point, fitted from samples taken while looking at known dots.
public struct Calibration: Sendable {
    private let center: [Double]
    private let weights: [Vec2]

    /// Fits a ridge regression. Returns nil when there are too few usable samples.
    public init?(samples: [(face: FaceSample, target: Vec2)], ridge: Double = 0.01) {
        let rows = samples.compactMap { sample in
            sample.face.gazeFeatures.map { (features: $0, target: sample.target) }
        }
        guard let width = rows.first?.features.count, rows.count >= width else { return nil }
        let count = Double(rows.count)

        // Center every input except the bias, so the penalty pulls toward the average pose.
        var center = [Double](repeating: 0, count: width)
        for row in rows {
            for i in 1..<width { center[i] += row.features[i] / count }
        }

        var normal = [[Double]](repeating: [Double](repeating: 0, count: width), count: width)
        var right = [Vec2](repeating: .zero, count: width)
        for row in rows {
            let f = zip(row.features, center).map { $0 - $1 }
            for i in 0..<width {
                right[i] += f[i] * row.target
                for j in 0..<width { normal[i][j] += f[i] * f[j] }
            }
        }
        for i in 1..<width { normal[i][i] += ridge * count }

        guard let weights = solve(normal, right) else { return nil }
        self.center = center
        self.weights = weights
    }

    /// The screen point being looked at, or nil when the eyes cannot be measured.
    public func gaze(for face: FaceSample) -> Vec2? {
        guard let features = face.gazeFeatures else { return nil }
        var point = Vec2.zero
        for i in weights.indices { point += (features[i] - center[i]) * weights[i] }
        return point
    }
}

/// Solves `matrix * x = right` by Gaussian elimination with partial pivoting.
private func solve(_ matrix: [[Double]], _ right: [Vec2]) -> [Vec2]? {
    var a = matrix
    var b = right
    let n = b.count
    for column in 0..<n {
        let pivot = (column..<n).max { abs(a[$0][column]) < abs(a[$1][column]) }!
        guard abs(a[pivot][column]) > 1e-12 else { return nil }
        a.swapAt(column, pivot)
        b.swapAt(column, pivot)
        for row in (column + 1)..<n {
            let factor = a[row][column] / a[column][column]
            for k in column..<n { a[row][k] -= factor * a[column][k] }
            b[row] -= factor * b[column]
        }
    }
    for row in (0..<n).reversed() {
        for k in (row + 1)..<n { b[row] -= a[row][k] * b[k] }
        b[row] /= a[row][row]
    }
    return b
}
