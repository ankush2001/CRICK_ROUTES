import Foundation
import Observation
import CRContract
import CRDomain

/// Single source of truth for the analysis screen. Video, ball strip, pitch map and
/// delivery card all read from here, so they cannot drift out of sync.
@Observable
final class AnalysisModel {
    enum Panel: String, CaseIterable, Identifiable {
        case pitchMap = "Pitch map", deliveries = "Deliveries"
        var id: String { rawValue }
    }

    /// A set of balls played back one after another: an insight's or a skill's evidence.
    struct EvidenceReel: Equatable {
        let title: String
        let deliveryIds: [String]
    }

    private(set) var result: AnalysisResult
    let zones: ZoneClassifier
    private(set) var insights: [PatternInsight]
    /// Skill metrics, in config order. Empty when the skills catalog isn't available.
    private(set) var skills: [SkillMetricOutcome]
    /// Every delivery except those the user marked "not a delivery", in video order.
    private(set) var deliveries: [Delivery]
    let playback: PlaybackController
    /// Metric definitions and drills. `nil` hides the Skills section.
    let catalog: SkillsCatalog?
    /// Review edits are saved to disk (own sessions) or kept in memory (bundled demos).
    let persistsEdits: Bool
    private(set) var saveError: String?

    private(set) var selectedID: String?
    /// The balls being played back ("Evidence Reel").
    private(set) var evidence: EvidenceReel?
    var categoryFilter: Set<ContactCategory> = []
    var hideLowConfidence = false
    var panel: Panel = .pitchMap
    /// Jump over the dead time between balls while playing.
    var skipBetweenBalls = true

    static let lowConfidence = 0.6
    private static let leadIn = 1.5   // seconds of run-up to show before release

    @ObservationIgnored private let zoneCache: [String: DeliveryZones]
    @ObservationIgnored private let bowlers: [String: Bowler]
    @ObservationIgnored private let patterns: PatternEvaluator
    @ObservationIgnored private let repository: (any SessionRepository)?
    @ObservationIgnored private var undoStack: [AnalysisResult] = []

    init(result: AnalysisResult, zones: ZoneClassifier, patterns: PatternEvaluator, playback: PlaybackController? = nil,
         catalog: SkillsCatalog? = nil, repository: (any SessionRepository)? = nil) {
        self.result = result
        self.zones = zones
        self.patterns = patterns
        self.catalog = catalog
        self.repository = repository
        self.persistsEdits = repository?.persistsEdits(for: result.sessionId) ?? false
        self.deliveries = Self.usable(result)
        self.insights = patterns.insights(for: result)
        self.skills = catalog?.metrics.evaluate(result) ?? []
        self.playback = playback ?? SimulatedPlayback(duration: result.input.durationSeconds)
        let bowlers = Dictionary(uniqueKeysWithValues: result.context.bowlers.map { ($0.id, $0) })
        self.bowlers = bowlers
        var cache: [String: DeliveryZones] = [:]
        for d in result.deliveries {
            if let z = zones.zones(of: d, bowler: d.bowlerId.flatMap { bowlers[$0] }) { cache[d.id] = z }
        }
        self.zoneCache = cache
        self.selectedID = deliveries.first?.id
        self.playback.onTimeUpdate = { [weak self] t in self?.timeDidChange(t) }
        if let first = deliveries.first { self.playback.seek(to: Self.cueTime(first)) }
    }

    // MARK: Derived

    var selected: Delivery? { selectedID.flatMap { id in deliveries.first { $0.id == id } } }
    var battingHand: BattingHand { result.input.battingHand }
    func zones(of d: Delivery) -> DeliveryZones? { zoneCache[d.id] }
    func bowler(of d: Delivery) -> Bowler? { d.bowlerId.flatMap { bowlers[$0] } }

    /// Zone bands to draw: spin config only when every bowler is a spinner.
    var mapZoneConfig: ZoneConfig {
        result.context.bowlers.allSatisfy({ $0.type == .spin }) && !result.context.bowlers.isEmpty ? zones.spin : zones.pace
    }

    var hasPitchData: Bool { !zoneCache.isEmpty }

    /// Length without line (contract 1.2, on-device ball tracking): the length strip instead of
    /// the pitch map. Nil when the result has line, is simulated, or no ball pass was asked for.
    var lengthStrip: LengthStrip? { hasPitchData ? nil : LengthStrip.make(result: result, zones: zones) }

    /// Ball speed with ranges (contract 1.3, on-device): nil for simulated results and for side-on
    /// pose-only sessions.
    var speedSummary: SpeedSummary? { SpeedSummary.make(result: result) }

    /// Deliveries passing the active filters (evidence reel overrides category filters).
    func isVisible(_ d: Delivery) -> Bool {
        if let evidence { return evidence.deliveryIds.contains(d.id) }
        if hideLowConfidence, (d.ball?.pitch?.confidence ?? 0) < Self.lowConfidence { return false }
        return categoryFilter.isEmpty || categoryFilter.contains(ContactCategory(d))
    }

    var isFiltering: Bool { evidence != nil || hideLowConfidence || !categoryFilter.isEmpty }
    var visibleCount: Int { deliveries.filter(isVisible).count }

    func insights(containing d: Delivery) -> [PatternInsight] {
        insights.filter { $0.evidenceDeliveryIds.contains(d.id) }
    }

    /// Balls worth a second look: unreviewed, or still an uncertain guess.
    var reviewQueue: [Delivery] { ReviewQueue.deliveries(in: result) }

    private static func usable(_ r: AnalysisResult) -> [Delivery] {
        r.deliveries.filter { $0.reviewState != .rejected }.sorted { $0.timing.start < $1.timing.start }
    }

    // MARK: Intents

    /// Tap on the pitch map, ball strip or list: select and cue the video to that ball.
    func select(_ id: String) {
        guard let d = deliveries.first(where: { $0.id == id }) else { return }
        selectedID = id
        playback.seek(to: Self.cueTime(d))
    }

    func step(_ offset: Int) {
        let pool = deliveries.filter(isVisible)
        guard !pool.isEmpty else { return }
        let current = pool.firstIndex { $0.id == selectedID } ?? (offset > 0 ? -1 : pool.count)
        let next = min(max(current + offset, 0), pool.count - 1)
        select(pool[next].id)
    }

    func togglePlay() {
        playback.isPlaying ? playback.pause() : playback.play()
    }

    func playEvidence(_ insight: PatternInsight) {
        playEvidence(insight.evidenceDeliveryIds, title: insight.title)
    }

    /// Plays just these balls, in video order, and dims everything else.
    func playEvidence(_ deliveryIds: [String], title: String, autoplay: Bool = true) {
        evidence = EvidenceReel(title: title, deliveryIds: deliveryIds)
        panel = .pitchMap
        if let first = deliveries.first(where: { deliveryIds.contains($0.id) }) {
            select(first.id)
            if autoplay { playback.play() }
        }
    }

    // MARK: Review

    /// Applies a Review Deck decision, recomputes insights and skills, and saves.
    func review(_ action: ReviewAction, deliveryId: String) {
        undoStack.append(result)
        update(result.applying(action, to: deliveryId))
    }

    var canUndoReview: Bool { !undoStack.isEmpty }

    func undoReview() {
        guard let previous = undoStack.popLast() else { return }
        update(previous)
    }

    private func update(_ newResult: AnalysisResult) {
        result = newResult
        deliveries = Self.usable(newResult)
        insights = patterns.insights(for: newResult)
        skills = catalog?.metrics.evaluate(newResult) ?? []
        if let id = selectedID, !deliveries.contains(where: { $0.id == id }) {
            selectedID = deliveries.first?.id
        }
        if let reel = evidence {
            let kept = reel.deliveryIds.filter { id in deliveries.contains { $0.id == id } }
            evidence = kept.isEmpty ? nil : EvidenceReel(title: reel.title, deliveryIds: kept)
        }
        guard let repository else { return }
        Task { [self] in
            do {
                try await repository.save(newResult)
                saveError = nil
            } catch {
                saveError = "Your review couldn't be saved (\(error.localizedDescription)). It still counts until you close the app; free up some space and review a ball again to save."
            }
        }
    }

    func clearFilters() {
        evidence = nil
        categoryFilter = []
        hideLowConfidence = false
    }

    func toggle(_ category: ContactCategory) {
        evidence = nil
        if categoryFilter.contains(category) { categoryFilter.remove(category) } else { categoryFilter.insert(category) }
    }

    // MARK: Sync

    private func timeDidChange(_ t: Double) {
        guard playback.isPlaying else { return }
        if let current = delivery(at: t) {
            if current.id != selectedID { selectedID = current.id }
            // Evidence reel / filters: when a visible ball ends, jump straight to the next visible one.
            if t > current.timing.end - 0.05, isFiltering || skipBetweenBalls { advancePast(current) }
        } else if skipBetweenBalls || isFiltering {
            // In dead time between balls.
            if let next = deliveries.first(where: { $0.timing.start > t && isVisible($0) }) {
                playback.seek(to: Self.cueTime(next))
            } else {
                playback.pause()
            }
        }
    }

    private func advancePast(_ d: Delivery) {
        if let next = deliveries.first(where: { $0.timing.start > d.timing.start && isVisible($0) }) {
            selectedID = next.id
            playback.seek(to: Self.cueTime(next))
        } else {
            playback.pause()
        }
    }

    func delivery(at t: Double) -> Delivery? {
        // Deliveries are sorted by start; binary search for the last one starting ≤ t.
        var lo = 0, hi = deliveries.count - 1, found: Int?
        while lo <= hi {
            let mid = (lo + hi) / 2
            if deliveries[mid].timing.start <= t { found = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        guard let i = found, t <= deliveries[i].timing.end else { return nil }
        return deliveries[i]
    }

    static func cueTime(_ d: Delivery) -> Double {
        max(d.timing.start, (d.timing.release ?? d.timing.start) - leadIn)
    }
}
