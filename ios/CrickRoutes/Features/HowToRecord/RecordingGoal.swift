import Foundation
import CRContract

/// "What do you want to measure?" (docs/HOW_TO_RECORD.md §1). The goal decides where the phone
/// goes, so picking one sets the session's `cameraPosition`.
enum RecordingGoal: String, CaseIterable, Identifiable {
    case batting, pitchMap, speed

    var id: String { rawValue }

    var title: String {
        switch self {
        case .batting: "Batting technique"
        case .pitchMap: "Pitch map"
        case .speed: "Speed"
        }
    }

    var subtitle: String {
        switch self {
        case .batting: "Footwork, head and balance. Film side-on."
        case .pitchMap: "Where the ball pitches. Film from behind the bowler."
        case .speed: "How fast the ball is. Coming soon."
        }
    }

    var symbol: String {
        switch self {
        case .batting: "figure.cricket"
        case .pitchMap: "scope"
        case .speed: "speedometer"
        }
    }

    /// Speed waits for the ball tracker and pitch map (BALL_TRACKING.md D1): not selectable yet.
    var isAvailable: Bool { self != .speed }

    /// The camera position the goal asks for. Speed's best view is side-on (§1), kept for when it opens.
    var cameraPosition: CameraPosition {
        switch self {
        case .batting, .speed: .sideOnOff
        case .pitchMap: .behindBowler
        }
    }

    /// The goal a camera position belongs to, or `nil` for positions no goal asks for
    /// (behind the batter, not sure). Speed never comes back: it can't be picked yet.
    init?(cameraPosition: CameraPosition) {
        switch cameraPosition {
        case .sideOnOff, .sideOnLeg: self = .batting
        case .behindBowler: self = .pitchMap
        case .behindBatter, .unknown: return nil
        }
    }

    var setup: CameraSetup { cameraPosition == .behindBowler ? .behindBowler : .sideOn }
}

/// Where the phone goes for a view (HOW_TO_RECORD.md §2, §3). Words only; `SetupDiagram` draws it.
enum CameraSetup: Equatable {
    case sideOn, behindBowler

    /// The setup card's line about the step after recording (behind the bowler only).
    static let calibrationNext = "Next, after you record: tap the stumps and creases at both ends on a still from the video (about 20 seconds), so length can be measured."

    var title: String {
        switch self {
        case .sideOn: "Side-on"
        case .behindBowler: "Behind the bowler"
        }
    }

    /// Short facts shown beside the diagram: (symbol, label, value).
    var facts: [(symbol: String, label: String, value: String)] {
        switch self {
        case .sideOn:
            [("arrow.left.and.right", "Distance", "16–18 m from the middle of the pitch"),
             ("arrow.up.and.down", "Height", "Chest height, 1.2–1.5 m"),
             ("iphone.landscape", "Phone", "Landscape, square on to the pitch")]
        case .behindBowler:
            [("arrow.left.and.right", "Distance", "3–4 m behind the bowler's stumps"),
             ("arrow.up.and.down", "Height", "2–2.5 m if you can, at least 1.3 m"),
             ("scope", "Aim", "In line with middle stump, both ends in view")]
        }
    }

    var steps: [String] {
        switch self {
        case .sideOn:
            ["Stand level with the middle of the pitch, square on to it.",
             "Go back about 16–18 m so both sets of stumps fit, with a little space beyond each.",
             "Hold the phone landscape on the tripod, at about chest height.",
             "Keep it straight: the creases look like vertical lines.",
             "Can't get that far back? Film the batter from closer. Batting analysis still works."]
        case .behindBowler:
            ["Put the tripod 3–4 m behind the bowler's stumps, in line with middle stump.",
             "Raise the phone as high as you safely can: 2–2.5 m is best, 1.3 m at least.",
             "Turn it so both sets of stumps and both creases are in the picture, with little sky.",
             "Make sure the bowler's run-up goes past the tripod, not through it.",
             "Weigh the tripod down with a bag so wind and footsteps can't shake it."]
        }
    }

    /// The "Why so high?" line (HOW_TO_RECORD.md §10), behind the bowler only.
    var whyNote: String? {
        switch self {
        case .sideOn: nil
        case .behindBowler: "Higher phones see the bounce better, so line and length are more accurate."
        }
    }
}
