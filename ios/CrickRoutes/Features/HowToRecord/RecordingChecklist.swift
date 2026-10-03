import Foundation

/// The pre-recording checklist (docs/HOW_TO_RECORD.md §8). Ticks are optional and never block
/// recording; unticked items only lower the expectation shown.
struct RecordingChecklist: Equatable {
    enum Item: String, CaseIterable, Identifiable {
        case tripod, frameRate, stumps, light, ball, storage

        var id: String { rawValue }

        var title: String {
            switch self {
            case .tripod: "Phone on a tripod or stand"
            case .frameRate: "Slow-mo at 240 fps"
            case .stumps: "Both sets of stumps in view"
            case .light: "Good light"
            case .ball: "A ball that shows up"
            case .storage: "At least 3 GB free"
            }
        }

        var detail: String {
            switch self {
            case .tripod:
                "Weighed down, not hand-held. A fence post works in a pinch."
            case .frameRate:
                "Recording here sets 240 fps for you. Every iPhone that runs the app (XS and XR or later) records 1080p at 240 fps. In the Camera app: Settings › Camera › Record Slo-mo › 1080p HD at 240 fps, then swipe to SLO-MO."
            case .stumps:
                "Both ends and both creases in the picture, with a little space beyond each."
            case .light:
                "Sun behind or beside the phone, never in the picture. Indoor nets are often too dark for 240 fps."
            case .ball:
                "At night, a white or pink ball shows up best. In daylight, a newer ball is easier to see."
            case .storage:
                "240 fps video uses about 0.5 GB a minute. Charge the phone too."
            }
        }

        var symbol: String {
            switch self {
            case .tripod: "camera.on.rectangle"
            case .frameRate: "slowmo"
            case .stumps: "line.3.horizontal"
            case .light: "sun.max"
            case .ball: "circle.fill"
            case .storage: "internaldrive"
            }
        }
    }

    private(set) var ticked: Set<Item> = []
    /// The user chose to skip the checklist; it folds away but keeps any ticks.
    var isSkipped = false

    func isTicked(_ item: Item) -> Bool { ticked.contains(item) }

    mutating func toggle(_ item: Item) {
        if ticked.contains(item) { ticked.remove(item) } else { ticked.insert(item) }
    }

    var tickedCount: Int { ticked.count }
    var allTicked: Bool { ticked.count == Item.allCases.count }

    /// The line under the checklist. Nothing is ever blocked; it only sets expectations.
    var expectation: String {
        if allTicked { return "All set. Keep the phone still once you start." }
        if ticked.isEmpty { return "Ticks are optional. The more you can tick, the more balls can be measured." }
        return "Some balls may not be measurable."
    }

    /// For a collapsed card and VoiceOver: "3 of 6 ticked".
    var summary: String { "\(ticked.count) of \(Item.allCases.count) ticked" }
}
