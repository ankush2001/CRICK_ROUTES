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

    let result: AnalysisResult
    let zones: ZoneClassifier
    let insights: [PatternInsight]
    let deliveries: [Delivery]
    let playback: PlaybackController

    private(set) var selectedID: String?
    /// The insight whose evidence is being played back ("Evidence Reel").
    private(set) var evidence: PatternInsight?
    var categoryFilter: Set<ContactCategory> = []
    var hideLowConfidence = false
    var panel: Panel = .pitchMap
    /// Jump over the dead time between balls while playing.
    var skipBetweenBalls = true

    static let lowConfidence = 0.6
    private static let leadIn = 1.5   // seconds of run-up to show before release

    @ObservationIgnored private let zoneCache: [String: DeliveryZones]
    @ObservationIgnored private let bowlers: [String: Bowler]

    init(result: AnalysisResult, zones: ZoneClassifier, patterns: PatternEvaluator, playback: PlaybackController? = nil) {
        self.result = result
        self.zones = zones
        self.deliveries = result.deliveries.sorted { $0.timing.start < $1.timing.start }
        self.insights = patterns.insights(for: result)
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

    /// Deliveries passing the active filters (evidence reel overrides category filters).
    func isVisible(_ d: Delivery) -> Bool {
        if let evidence { return evidence.evidenceDeliveryIds.contains(d.id) }
        if hideLowConfidence, (d.ball?.pitch?.confidence ?? 0) < Self.lowConfidence { return false }
        return categoryFilter.isEmpty || categoryFilter.contains(ContactCategory(d))
    }

    var isFiltering: Bool { evidence != nil || hideLowConfidence || !categoryFilter.isEmpty }
    var visibleCount: Int { deliveries.filter(isVisible).count }

    func insights(containing d: Delivery) -> [PatternInsight] {
        insights.filter { $0.evidenceDeliveryIds.contains(d.id) }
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
        evidence = insight
        panel = .pitchMap
        if let first = deliveries.first(where: { insight.evidenceDeliveryIds.contains($0.id) }) {
            select(first.id)
            playback.play()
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
