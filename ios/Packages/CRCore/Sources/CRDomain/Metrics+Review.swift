import Foundation
import CRContract

// Review Deck: the user confirms or corrects what the engine saw. Labels feed straight back
// into skill metrics and patterns (runs, contact, shot type), so they live beside the metrics.

/// Fields the user can change on a ball. `nil` = leave as it is.
public struct DeliveryCorrection: Sendable, Equatable {
    public var shotType: ShotType?
    public var contactQuality: ContactQuality?
    public var runs: Int?
    public var dismissal: Dismissal?

    public init(shotType: ShotType? = nil, contactQuality: ContactQuality? = nil, runs: Int? = nil, dismissal: Dismissal? = nil) {
        self.shotType = shotType
        self.contactQuality = contactQuality
        self.runs = runs
        self.dismissal = dismissal
    }
}

public enum ReviewAction: Sendable, Equatable {
    /// "Looks right": what the user was shown becomes a user label.
    case confirm
    /// Change some fields; the rest shown are taken as confirmed.
    case correct(DeliveryCorrection)
    /// "Not a delivery": ignored by every metric and pattern.
    case reject
}

public enum ReviewQueue {
    /// Fields shown on a review card below this confidence put the ball in the queue.
    public static let lowConfidence = 0.6

    /// Unreviewed balls, plus balls whose shot or contact is still an uncertain engine guess.
    public static func needsReview(_ d: Delivery, below threshold: Double = lowConfidence) -> Bool {
        switch d.reviewState {
        case .rejected: return false
        case .unreviewed, .unknown: return true
        case .confirmed, .corrected:
            func uncertain<V>(_ m: Measured<V>?) -> Bool {
                guard let m else { return false }
                return m.source != .userLabeled && m.confidence < threshold
            }
            return uncertain(d.shot?.type) || uncertain(d.contact?.quality)
        }
    }

    /// Balls to review, least confident first, then in bowling order.
    public static func deliveries(in result: AnalysisResult, below threshold: Double = lowConfidence) -> [Delivery] {
        result.deliveries.filter { needsReview($0, below: threshold) }
            .sorted { a, b in
                let ca = reviewConfidence(a), cb = reviewConfidence(b)
                if (ca < threshold) != (cb < threshold) { return ca < threshold }
                return a.index < b.index
            }
    }

    /// The lowest confidence among the facts a review card shows.
    public static func reviewConfidence(_ d: Delivery) -> Double {
        [d.shot?.type?.confidence, d.contact?.quality?.confidence, d.overallConfidence].compactMap { $0 }.min() ?? 0
    }
}

extension Delivery {
    public func applying(_ action: ReviewAction) -> Delivery {
        var d = self
        switch action {
        case .reject:
            d.reviewState = .rejected
        case .confirm:
            d.labelShownFields()
            if d.reviewState != .corrected { d.reviewState = .confirmed }
        case .correct(let c):
            d.labelShownFields()
            var changed = false
            func label<V>(_ value: V) -> Measured<V> { Measured(value, confidence: 1, source: .userLabeled) }

            if let shot = c.shotType, shot != d.shot?.type?.value {
                changed = true
                var s = d.shot ?? .empty()
                s.type = label(shot)
                if shot == .leave { s.directionDeg = nil }
                d.shot = s
                if shot == .leave && c.contactQuality == nil {
                    // A leave has no contact, so any timing guess no longer applies.
                    var contact = Contact.empty()
                    contact.quality = label(.noContact)
                    d.contact = contact
                }
            }
            if let quality = c.contactQuality, quality != d.contact?.quality?.value {
                changed = true
                var contact = d.contact ?? .empty()
                contact.quality = label(quality)
                d.contact = contact
            }
            if let runs = c.runs, runs != d.outcome?.runs?.value || d.outcome?.runs?.source != .userLabeled {
                changed = changed || runs != d.outcome?.runs?.value
                var outcome = d.outcome ?? .empty()
                outcome.runs = label(runs)
                d.outcome = outcome
            }
            if let dismissal = c.dismissal, dismissal != d.outcome?.dismissal?.value || d.outcome?.dismissal?.source != .userLabeled {
                changed = changed || dismissal != d.outcome?.dismissal?.value
                var outcome = d.outcome ?? .empty()
                outcome.dismissal = label(dismissal)
                d.outcome = outcome
            }
            d.reviewState = changed || d.reviewState == .corrected ? .corrected : .confirmed
        }
        return d
    }

    /// The user saw these facts and didn't change them: they're now user labels.
    private mutating func labelShownFields() {
        func relabel<V>(_ m: inout Measured<V>?) {
            guard let v = m?.value else { return }
            m = Measured(v, confidence: 1, source: .userLabeled)
        }
        if var s = shot { relabel(&s.type); shot = s }
        if var c = contact { relabel(&c.quality); contact = c }
        if var o = outcome { relabel(&o.runs); relabel(&o.dismissal); outcome = o }
    }
}

/// The contract's nested value types only have module-internal memberwise initialisers, and
/// every field is optional, so an empty one is built by decoding `{}`.
private protocol EmptyDecodable: Decodable {}
extension EmptyDecodable {
    static func empty() -> Self {
        // Cannot fail: all fields of the conforming types are optional.
        try! JSONDecoder().decode(Self.self, from: Data("{}".utf8))
    }
}
extension Delivery.Shot: EmptyDecodable {}
extension Delivery.Contact: EmptyDecodable {}
extension Delivery.Outcome: EmptyDecodable {}

extension AnalysisResult {
    /// Copy with one delivery reviewed. Unknown ids are ignored.
    public func applying(_ action: ReviewAction, to deliveryId: String) -> AnalysisResult {
        var r = self
        if let i = r.deliveries.firstIndex(where: { $0.id == deliveryId }) {
            r.deliveries[i] = r.deliveries[i].applying(action)
        }
        return r
    }
}
