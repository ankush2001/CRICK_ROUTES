import Foundation
import CRScoring

/// Scorecard export (Cycle 1 #5): a printable PDF scorecard and a ball-by-ball CSV, shared from
/// the scorecard through the share sheet. Both come from the match's events (after corrections),
/// mark balls edited after scoring, and include the change log. Only names are exported: never
/// phone numbers or any other contact detail (juniors included).
///
/// Kept apart from `Scorecard*` on purpose: share cards (#14) will live there.
enum MatchExport {
    enum Format: String, CaseIterable, Identifiable {
        case pdf, csv
        var id: String { rawValue }
        var title: String {
            switch self {
            case .pdf: "Scorecard (PDF)"
            case .csv: "Ball by ball (CSV)"
            }
        }
        var icon: String {
            switch self {
            case .pdf: "doc.richtext"
            case .csv: "tablecells"
            }
        }
    }

    /// Writes the export to a temporary file named after the match, for the share sheet.
    static func file(_ format: Format, for match: Match, now: Date = Date()) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Exports", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("\(fileName(for: match)).\(format.rawValue)")
        switch format {
        case .pdf: try MatchExportPDF.data(for: match, now: now).write(to: url, options: .atomic)
        case .csv: try Data(csv(for: match).utf8).write(to: url, options: .atomic)
        }
        return url
    }

    /// "Strikers v Titans 2026-10-01": safe on every file system.
    static func fileName(for match: Match) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        let raw = "\(match.title) \(f.string(from: match.config.date))"
        let allowed = CharacterSet.alphanumerics.union(.whitespaces).union(CharacterSet(charactersIn: "-_"))
        let cleaned = String(raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" })
        return String(cleaned.prefix(80)).trimmingCharacters(in: .whitespaces)
    }

    // MARK: CSV

    static let csvColumns = ["innings", "batting_team", "over", "ball", "bowler", "batter", "non_striker",
                             "bat_runs", "extra", "extra_runs", "runs", "boundary", "wall", "wicket", "player_out",
                             "fielder", "score", "edited"]
    static let changeLogColumns = ["change", "when", "by", "what", "from", "to"]

    /// One row per delivery (and retirement), in order, after corrections: `runs` is everything
    /// the batting side got off it (penalties included) and `score` the innings total after it,
    /// so each innings' last `score` is its scorecard total. `edited` is `yes` for a ball changed
    /// after scoring. If the match was edited, a blank line and the change log follow.
    static func csv(for match: Match) -> String {
        let state = try? match.state()
        var rows: [[String]] = [csvColumns]
        var totals: [Int: (runs: Int, wickets: Int)] = [:]
        for d in match.deliveries() {
            let b = d.ball
            let runs = runs(off: b, config: match.config)
            var total = totals[d.innings] ?? (0, 0)
            total.runs += runs
            if b.wicket != nil { total.wickets += 1 }
            totals[d.innings] = total
            let batting = state?.innings[safe: d.innings]?.battingTeam
            rows.append([
                "\(d.innings + 1)",
                batting.map { match.team($0)?.name ?? $0.rawValue } ?? "",
                "\(d.over)",
                d.label,
                d.bowler.map(match.name(of:)) ?? "",
                match.name(of: d.striker),
                d.nonStriker.map(match.name(of:)) ?? "",
                "\(b.batRuns)",
                b.extra.map(extraName) ?? "",
                "\(b.extraRuns)",
                "\(runs)",
                b.isBoundary ? "yes" : "no",
                b.wall.map(\.name) ?? "",
                b.wicket.map { MatchText.kindName($0.kind).lowercased() } ?? "",
                b.wicket.map { match.name(of: $0.batter) } ?? "",
                b.wicket?.fielder.map(match.name(of:)) ?? "",
                "\(total.runs)/\(total.wickets)",
                d.isEdited ? "yes" : "no",
            ])
        }
        let log = match.changeLog()
        // House rules (Cycle 2 #6): after the balls, like the change log, so the ball table keeps
        // its columns. Wall and roof hits are in the `wall` column.
        if let rules = match.config.houseRulesSummary {
            rows.append([])
            rows.append([rules])
        }
        if !log.isEmpty {
            rows.append([])
            rows.append(changeLogColumns)
            for entry in log {
                let when = entry.correction.at.formatted(.iso8601)
                let by = entry.correction.byName ?? ""
                if entry.changes.isEmpty { rows.append([entry.title, when, by, "", "", ""]) }
                for change in entry.changes {
                    rows.append([entry.title, when, by, change.what, change.from, change.to])
                }
            }
        }
        return rows.map { $0.map(csvField).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    /// Everything the batting side got off one ball: bat runs, extras run, and the wide or
    /// no-ball penalty from the match's rules.
    static func runs(off ball: BallEvent, config: MatchConfig) -> Int {
        let penalty = ball.extra == .wide ? config.wideRuns : ball.extra == .noBall ? config.noBallRuns : 0
        return ball.batRuns + ball.extraRuns + penalty
    }

    static func extraName(_ kind: ExtraKind) -> String {
        switch kind {
        case .wide: "wide"
        case .noBall: "no ball"
        case .bye: "bye"
        case .legBye: "leg bye"
        }
    }

    /// Quotes a field when it needs it, and stops a spreadsheet reading a name as a formula.
    static func csvField(_ value: String) -> String {
        var v = value
        if let first = v.first, "=+-@\t\r".contains(first), Int(v) == nil { v = "'" + v }
        guard v.contains(where: { ",\"\r\n".contains($0) }) else { return v }
        return "\"" + v.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
