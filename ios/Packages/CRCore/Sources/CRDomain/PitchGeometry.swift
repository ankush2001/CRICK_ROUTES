import Foundation
import CRContract

/// Where the pitch map is drawn from.
public enum PitchViewpoint: Sendable {
    /// Looking down the pitch from behind the bowler (TV-style). Batter at the far end.
    case fromBowler
    /// Looking down the pitch from behind the batter.
    case fromBatter
}

/// Converts batter-frame contract coordinates into drawing coordinates.
///
/// All analysis runs in the batter frame (off side = +x for both hands). Only drawing
/// needs to know which *screen* side the off side falls on:
/// a right-hander faces the off side, so seen from the bowler's end their off side is
/// on screen-left; for a left-hander it is on screen-right. Viewing from behind the
/// batter reverses both.
public enum PitchGeometry {
    public static let pitchLengthM = 20.12
    public static let pitchHalfWidthM = 1.52
    public static let stumpsHalfWidthM = 0.1143
    public static let creaseToStumpsM = 1.22

    /// +1 when the off side draws towards screen-right, -1 towards screen-left.
    public static func offSideScreenSign(hand: BattingHand, viewpoint: PitchViewpoint) -> Double {
        let rightHander: Double = hand == .left ? 1 : -1   // from bowler: RHB off = left
        return viewpoint == .fromBowler ? rightHander : -rightHander
    }

    /// Lateral screen offset in metres from the middle-stump line (+ = screen-right).
    public static func screenX(_ point: PitchPoint, hand: BattingHand, viewpoint: PitchViewpoint) -> Double {
        point.x * offSideScreenSign(hand: hand, viewpoint: viewpoint)
    }

    /// Shot direction (degrees, + = off side) to a screen angle for a wagon wheel drawn
    /// from behind the batter, where 0° = straight up the screen and + = clockwise.
    public static func wagonWheelScreenDegrees(_ directionDeg: Double, hand: BattingHand) -> Double {
        directionDeg * offSideScreenSign(hand: hand, viewpoint: .fromBatter)
    }
}
