import Foundation
import Observation
import CRCamera

/// Camera Link phase 1 state shared by Home, Analyse and Settings: the import card and a clip
/// waiting to be imported by the Analyse tab. The rules live in `ImportCardPlanner` (CRCamera).
@Observable
final class CameraLinkCenter {
    private(set) var card: ImportCard?
    /// A clip the card asked the Analyse tab to import (consumed by `NewAnalysisScreen`).
    var pendingImport: CameraClipCandidate?

    @ObservationIgnored let library: any CameraClipLibrary
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let now: () -> Date

    init(library: (any CameraClipLibrary)? = nil, defaults: UserDefaults? = nil, now: @escaping () -> Date = { Date() }) {
        let d = defaults ?? DataLocation.defaults
        #if DEBUG
        if library == nil, SeededCameraClipLibrary.requested {
            // UI tests: the setting is on, today's clips count, and the seeded camera is a Nano.
            d.set(true, forKey: CameraLinkSettings.lookForNewClipsKey)
            CameraLinkSettings.setLastCheck(Date(timeIntervalSinceNow: -3600), in: d)
            d.set(CameraModel.osmoNano.rawValue, forKey: CameraLinkSettings.lastDJIModelKey)
            self.library = SeededCameraClipLibrary()
            self.defaults = d
            self.now = now
            return
        }
        #endif
        self.library = library ?? PhotoKitCameraClipLibrary()
        self.defaults = d
        self.now = now
    }

    var lookForNewClips: Bool { CameraLinkSettings.lookForNewClips(in: defaults) }

    /// Checks Photos for new camera clips (on app open and when Home appears). Never asks for access.
    func refresh() async {
        guard lookForNewClips, let since = CameraLinkSettings.lastCheck(in: defaults) else { card = nil; return }
        let access = library.access()
        let candidates = access == .granted ? await library.recentVideos(since: since) : []
        card = ImportCardPlanner.card(candidates: candidates, lastCheck: since, optedIn: true, access: access,
                                      djiModel: CameraLinkSettings.lastDJIModel(in: defaults))
    }

    /// "Analyse": the newest clip goes to the Analyse tab; the card's clips stop being new.
    func analyse() {
        guard let card else { return }
        handled(card)
        pendingImport = card.newest
    }

    func dismiss() {
        guard let card else { return }
        handled(card)
    }

    private func handled(_ card: ImportCard) {
        CameraLinkSettings.setLastCheck(ImportCardPlanner.lastCheck(after: card, previous: CameraLinkSettings.lastCheck(in: defaults)), in: defaults)
        self.card = nil
    }

    /// Turns "Look for new camera clips" on or off. Turning it on asks for Photos access; if it's
    /// refused the setting stays off and the returned text explains the fallback.
    func setLookForNewClips(_ on: Bool) async -> String? {
        guard on else {
            defaults.set(false, forKey: CameraLinkSettings.lookForNewClipsKey)
            card = nil
            return nil
        }
        var access = library.access()
        if access == .notAsked { access = await library.requestAccess() }
        guard access == .granted else {
            defaults.set(false, forKey: CameraLinkSettings.lookForNewClipsKey)
            return CameraLinkSettings.deniedNote
        }
        defaults.set(true, forKey: CameraLinkSettings.lookForNewClipsKey)
        CameraLinkSettings.setLastCheck(ImportCardPlanner.initialLastCheck(enabledAt: now()), in: defaults)
        await refresh()
        return nil
    }
}
