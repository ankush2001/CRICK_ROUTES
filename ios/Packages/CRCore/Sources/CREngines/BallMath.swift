import Foundation

// Small, dependency-free linear algebra for the ball engine (calibration and fits).
// Foundation only, so it runs in `swift test` anywhere.

typealias Vec3 = SIMD3<Double>

@inline(__always) func dot(_ a: Vec3, _ b: Vec3) -> Double { (a * b).sum() }
@inline(__always) func cross(_ a: Vec3, _ b: Vec3) -> Vec3 {
    Vec3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}
@inline(__always) func norm(_ a: Vec3) -> Double { dot(a, a).squareRoot() }

/// A 3×3 matrix stored by rows.
struct Mat3: Equatable, Sendable {
    var r0: Vec3, r1: Vec3, r2: Vec3

    static let identity = Mat3(r0: Vec3(1, 0, 0), r1: Vec3(0, 1, 0), r2: Vec3(0, 0, 1))

    init(r0: Vec3, r1: Vec3, r2: Vec3) { self.r0 = r0; self.r1 = r1; self.r2 = r2 }
    init(columns c0: Vec3, _ c1: Vec3, _ c2: Vec3) {
        r0 = Vec3(c0.x, c1.x, c2.x); r1 = Vec3(c0.y, c1.y, c2.y); r2 = Vec3(c0.z, c1.z, c2.z)
    }
    init(rowMajor m: [Double]) {
        r0 = Vec3(m[0], m[1], m[2]); r1 = Vec3(m[3], m[4], m[5]); r2 = Vec3(m[6], m[7], m[8])
    }

    var rowMajor: [Double] { [r0.x, r0.y, r0.z, r1.x, r1.y, r1.z, r2.x, r2.y, r2.z] }
    var transposed: Mat3 { Mat3(columns: r0, r1, r2) }
    func column(_ i: Int) -> Vec3 { Vec3(r0[i], r1[i], r2[i]) }

    static func * (m: Mat3, v: Vec3) -> Vec3 { Vec3(dot(m.r0, v), dot(m.r1, v), dot(m.r2, v)) }
    static func * (a: Mat3, b: Mat3) -> Mat3 {
        let bt = b.transposed
        return Mat3(r0: Vec3(dot(a.r0, bt.r0), dot(a.r0, bt.r1), dot(a.r0, bt.r2)),
                    r1: Vec3(dot(a.r1, bt.r0), dot(a.r1, bt.r1), dot(a.r1, bt.r2)),
                    r2: Vec3(dot(a.r2, bt.r0), dot(a.r2, bt.r1), dot(a.r2, bt.r2)))
    }

    var determinant: Double { dot(r0, cross(r1, r2)) }

    var inverse: Mat3? {
        let det = determinant
        guard abs(det) > 1e-15 else { return nil }
        // Rows of the inverse are the cross products of the columns, over the determinant.
        let c0 = column(0), c1 = column(1), c2 = column(2)
        return Mat3(r0: cross(c1, c2) / det, r1: cross(c2, c0) / det, r2: cross(c0, c1) / det)
    }

    /// Rodrigues: the rotation by `|v|` radians about `v`.
    static func rotation(_ v: Vec3) -> Mat3 {
        let theta = norm(v)
        guard theta > 1e-12 else {
            // First order: I + [v]x
            return Mat3(r0: Vec3(1, -v.z, v.y), r1: Vec3(v.z, 1, -v.x), r2: Vec3(-v.y, v.x, 1))
        }
        let k = v / theta, c = cos(theta), s = sin(theta), t = 1 - c
        return Mat3(r0: Vec3(t * k.x * k.x + c, t * k.x * k.y - s * k.z, t * k.x * k.z + s * k.y),
                    r1: Vec3(t * k.x * k.y + s * k.z, t * k.y * k.y + c, t * k.y * k.z - s * k.x),
                    r2: Vec3(t * k.x * k.z - s * k.y, t * k.y * k.z + s * k.x, t * k.z * k.z + c))
    }

    /// The rotation vector of a rotation matrix (inverse of `rotation(_:)`).
    var rotationVector: Vec3 {
        let cosT = max(-1, min(1, (r0.x + r1.y + r2.z - 1) / 2))
        let theta = acos(cosT)
        let w = Vec3(r2.y - r1.z, r0.z - r2.x, r1.x - r0.y)
        if theta < 1e-9 { return w / 2 }
        if Double.pi - theta < 1e-6 {
            // Near 180°: the axis is the column of (R + I) with the largest norm.
            let a = Mat3(r0: r0 + Vec3(1, 0, 0), r1: r1 + Vec3(0, 1, 0), r2: r2 + Vec3(0, 0, 1))
            let cols = [a.column(0), a.column(1), a.column(2)]
            let best = cols.max { norm($0) < norm($1) }!
            return best / norm(best) * theta
        }
        return w * (theta / (2 * sin(theta)))
    }
}

/// Solves the square system `a · x = b` by Gaussian elimination with partial pivoting.
/// `a` is row-major n×n. Returns nil when the matrix is singular.
func solveLinear(_ a: [Double], _ b: [Double]) -> [Double]? {
    let n = b.count
    precondition(a.count == n * n)
    var m = a, rhs = b
    for col in 0..<n {
        var pivot = col
        var best = abs(m[col * n + col])
        for r in (col + 1)..<max(col + 1, n) where abs(m[r * n + col]) > best {
            best = abs(m[r * n + col]); pivot = r
        }
        guard best > 1e-300 else { return nil }
        if pivot != col {
            for c in 0..<n { m.swapAt(col * n + c, pivot * n + c) }
            rhs.swapAt(col, pivot)
        }
        let d = m[col * n + col]
        for r in (col + 1)..<max(col + 1, n) {
            let f = m[r * n + col] / d
            guard f != 0 else { continue }
            for c in col..<n { m[r * n + c] -= f * m[col * n + c] }
            rhs[r] -= f * rhs[col]
        }
    }
    var x = [Double](repeating: 0, count: n)
    for r in stride(from: n - 1, through: 0, by: -1) {
        var s = rhs[r]
        for c in (r + 1)..<max(r + 1, n) { s -= m[r * n + c] * x[c] }
        x[r] = s / m[r * n + r]
    }
    return x.allSatisfy(\.isFinite) ? x : nil
}

/// Inverse of a symmetric positive-definite (or at least invertible) n×n matrix, row-major.
func invertMatrix(_ a: [Double], n: Int) -> [Double]? {
    var out = [Double](repeating: 0, count: n * n)
    for j in 0..<n {
        var e = [Double](repeating: 0, count: n)
        e[j] = 1
        guard let col = solveLinear(a, e) else { return nil }
        for i in 0..<n { out[i * n + j] = col[i] }
    }
    return out
}

/// Weighted least-squares polynomial fit `y ≈ Σ c_k x^k` (degree ≤ 3). Returns nil when underdetermined.
func polyfit(_ x: [Double], _ y: [Double], degree: Int) -> [Double]? {
    let k = degree + 1
    guard x.count == y.count, x.count >= k else { return nil }
    var ata = [Double](repeating: 0, count: k * k), aty = [Double](repeating: 0, count: k)
    for (xi, yi) in zip(x, y) {
        var p = [Double](repeating: 1, count: k)
        for j in 1..<max(1, k) { p[j] = p[j - 1] * xi }
        for r in 0..<k {
            aty[r] += p[r] * yi
            for c in 0..<k { ata[r * k + c] += p[r] * p[c] }
        }
    }
    return solveLinear(ata, aty)
}

func polyval(_ c: [Double], _ x: Double) -> Double {
    c.reversed().reduce(0) { $0 * x + $1 }
}

/// numpy-style median (mean of the two middle values for an even count).
func ballMedian(_ values: [Double]) -> Double? {
    guard !values.isEmpty else { return nil }
    let s = values.sorted()
    let m = s.count / 2
    return s.count % 2 == 1 ? s[m] : (s[m - 1] + s[m]) / 2
}

/// Standard normal cumulative distribution.
func normalCDF(_ z: Double) -> Double { 0.5 * (1 + erf(z / 2.0.squareRoot())) }
