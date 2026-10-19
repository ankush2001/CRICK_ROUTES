import Foundation
import CRContract

/// Per-ball honesty for the striker crop: when the pose source marked the frames around a ball's
/// release as "not visible" (`PoseFrame.gap`), the ball says why it has no body measurements
/// (`Delivery.movementGap`) and one warning names those balls. Nothing is guessed in their place.
public enum StrikerGaps {
    /// Seconds either side of the release (or of the first movement) that decide a ball's gap.
    public static let halfWindow = 0.5
    /// Share of those frames that must be "not visible" for the ball to count as not visible.
    public static let minShare = 0.5

    /// The reason for one ball, from the frames around `moment`. `nil` when the batter was visible
    /// (or the source doesn't report visibility, as in full-frame mode).
    public static func gap(at moment: Double, frames: [PoseFrame]) -> MovementGap? {
        let near = frames.filter { abs($0.time - moment) <= halfWindow }
        guard !near.isEmpty else { return nil }
        var counts: [StrikerGap: Int] = [:]
        for f in near { if let g = f.gap { counts[g, default: 0] += 1 } }
        let total = counts.values.reduce(0, +)
        guard Double(total) >= minShare * Double(near.count) else { return nil }
        // Hidden beats too small beats not found when tied: it is the most specific.
        var top = StrikerGap.hidden
        for g in [StrikerGap.tooSmall, .notFound] where (counts[g] ?? 0) > (counts[top] ?? 0) { top = g }
        switch top {
        case .hidden: return .batterHidden
        case .tooSmall: return .batterTooFar
        case .notFound: return .batterNotFound
        }
    }

    /// The moment a ball's visibility is judged at: the release when the ball was tracked, else
    /// the batter's first movement (the end of the pose window's pre-roll).
    static func moment(_ d: Delivery, preRoll: Double) -> Double {
        d.timing.release ?? min(d.timing.end, d.timing.start + preRoll)
    }

    /// Sets `movementGap` on every ball without body measurements whose release the batter wasn't
    /// visible for, and adds (or replaces) the `BATTER_NOT_VISIBLE` warning naming them.
    public static func annotate(_ result: inout AnalysisResult, frames: [PoseFrame], preRoll: Double = PoseThresholds.standard.preRollSeconds) {
        guard frames.contains(where: { $0.gap != nil }) else { return }
        for i in result.deliveries.indices where result.deliveries[i].movement == nil {
            result.deliveries[i].movementGap = gap(at: moment(result.deliveries[i], preRoll: preRoll), frames: frames)
        }
        result.warnings.removeAll { $0.code == .batterNotVisible }
        let hidden = result.deliveries.filter { $0.movementGap == .batterHidden }.map(\.index)
        let far = result.deliveries.filter { $0.movementGap == .batterTooFar }.map(\.index)
        let missing = result.deliveries.filter { $0.movementGap == .batterNotFound }.map(\.index)
        var parts: [String] = []
        if !hidden.isEmpty { parts.append("\(balls(hidden)): batter hidden at release (usually by the bowler)") }
        if !far.isEmpty { parts.append("\(balls(far)): batter too far from the camera") }
        if !missing.isEmpty { parts.append("\(balls(missing)): batter not found at the crease") }
        guard !parts.isEmpty else { return }
        result.warnings.append(AnalysisWarning(
            code: .batterNotVisible,
            message: parts.joined(separator: "; ") + ". Body movement wasn't measured on these balls. Filming side-on, nearer the batter, avoids this.",
            affects: [.pose]))
    }

    static func balls(_ n: [Int]) -> String {
        (n.count == 1 ? "Ball " : "Balls ") + n.map(String.init).joined(separator: ", ")
    }
}
