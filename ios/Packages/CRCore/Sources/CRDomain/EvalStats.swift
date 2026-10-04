import Foundation

/// Small-sample statistics for the evaluation set: agreement with a 95% Wilson interval, and
/// errors with a 95% t interval on the mean absolute error. Pure and tested with known values.
public enum EvalStats {
    /// z for a two-sided 95% interval.
    public static let z95 = 1.959964

    /// Wilson score interval for `k` successes out of `n`. Nil when n is 0.
    public static func wilson(_ k: Int, _ n: Int, z: Double = z95) -> ClosedRange<Double>? {
        guard n > 0, k >= 0, k <= n else { return nil }
        let nn = Double(n), p = Double(k) / nn, z2 = z * z
        let denom = 1 + z2 / nn
        let centre = (p + z2 / (2 * nn)) / denom
        let half = z * ((p * (1 - p) / nn + z2 / (4 * nn * nn)).squareRoot()) / denom
        return max(0, centre - half)...min(1, centre + half)
    }

    /// Two-sided 95% Student t critical values for 1…30 degrees of freedom; 1.96 beyond.
    static let t95: [Double] = [12.706, 4.303, 3.182, 2.776, 2.571, 2.447, 2.365, 2.306, 2.262, 2.228,
                                2.201, 2.179, 2.160, 2.145, 2.131, 2.120, 2.110, 2.101, 2.093, 2.086,
                                2.080, 2.074, 2.069, 2.064, 2.060, 2.056, 2.052, 2.048, 2.045, 2.042]

    public static func tCritical95(df: Int) -> Double {
        df >= 1 && df <= t95.count ? t95[df - 1] : z95
    }

    public static func mean(_ xs: [Double]) -> Double? {
        xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count)
    }

    public static func median(_ xs: [Double]) -> Double? {
        guard !xs.isEmpty else { return nil }
        let s = xs.sorted(), m = s.count / 2
        return s.count % 2 == 1 ? s[m] : (s[m - 1] + s[m]) / 2
    }

    /// Sample standard deviation (n − 1). Nil under 2 values.
    public static func sd(_ xs: [Double]) -> Double? {
        guard xs.count >= 2, let m = mean(xs) else { return nil }
        return (xs.map { ($0 - m) * ($0 - m) }.reduce(0, +) / Double(xs.count - 1)).squareRoot()
    }

    /// 95% t interval for the mean of `xs`, floored at 0 when `nonNegative`. Nil under 2 values.
    public static func meanInterval95(_ xs: [Double], nonNegative: Bool = false) -> ClosedRange<Double>? {
        guard let m = mean(xs), let s = sd(xs) else { return nil }
        let half = tCritical95(df: xs.count - 1) * s / Double(xs.count).squareRoot()
        let lo = nonNegative ? max(0, m - half) : m - half
        return lo...(m + half)
    }
}
