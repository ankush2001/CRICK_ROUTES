import Foundation
import CRScoring
import CRDomain

/// Editing past balls (Cycle 1 #4). Every change is a correction event appended to the match
/// (`Match.correct`), never a rewrite, so the change log can always show who changed what.
extension AppEnvironment {
    /// Whether this phone may edit `match`'s past balls: it isn't a received snapshot or handed
    /// over, and (when accounts exist) the current account is the owner or a scorer.
    func canEdit(_ match: Match) -> Bool {
        !matchAccess.isViewOnly(match.id) && match.config.canEdit(accountID: currentAccountID)
    }

    /// Applies `edit` to the stored match and saves it. Returns nil on success, or a plain
    /// message saying why the change can't be made (nothing is saved then).
    @discardableResult
    func applyCorrection(_ edit: CorrectionEdit, to matchID: String, adding player: ScoringPlayer? = nil) -> String? {
        guard var match = scoring.match(matchID) else { return "This match couldn't be found." }
        guard canEdit(match) else { return "Only the match's owner or scorers can edit it. You can still see the change log." }
        do {
            try match.correct(edit, by: currentAccountID, byName: auth.currentAccount?.displayName, adding: player)
        } catch let ScoringError.invalidCorrection(reason) {
            return reason.message(names: match.name(of:))
        } catch {
            return "That change couldn't be made."
        }
        scoring.save(match)
        return nil
    }
}

/// What an edit would do, before it's saved: the new match, or why it can't be made.
enum CorrectionPreview {
    case ok(Match)
    /// The form still matches what's recorded.
    case unchanged
    case rejected(String)

    var isOK: Bool {
        if case .ok = self { return true }
        return false
    }

    static func of(_ edit: CorrectionEdit, on match: Match) -> CorrectionPreview {
        var copy = match
        do {
            try copy.correct(edit)
            return .ok(copy)
        } catch ScoringError.invalidCorrection(.noChange) {
            return .unchanged
        } catch let ScoringError.invalidCorrection(reason) {
            return .rejected(reason.message(names: match.name(of:)))
        } catch {
            return .rejected("That change couldn't be made.")
        }
    }

    /// "STR 45-3 → 48-3" style lines: how the score and the result change.
    static func effects(from before: Match, to after: Match) -> [String] {
        guard let s0 = try? before.state(), let s1 = try? after.state() else { return [] }
        var out: [String] = []
        for (a, b) in zip(s0.innings, s1.innings) where a.runs != b.runs || a.wickets != b.wickets {
            let team = after.team(b.battingTeam)?.shortName ?? b.battingTeam.rawValue
            out.append("\(team) \(a.runs)-\(a.wickets) → \(b.runs)-\(b.wickets)")
        }
        let r0 = before.headline(s0), r1 = after.headline(s1)
        if r0 != r1 { out.append("\(r0) → \(r1)") }
        return out
    }
}
