import UIKit
import CRScoring

/// The printable scorecard (A4, black on white): header and result, each innings' batting,
/// extras, total, fall of wickets and bowling, the over-by-over balls with edited ones marked,
/// and the change log. Drawn with UIKit's PDF renderer; no dependencies.
enum MatchExportPDF {
    static let pageSize = CGSize(width: 595, height: 842) // A4 in points
    static let editedMark = "*"

    static func data(for match: Match, now: Date = Date()) -> Data {
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: pageSize), format: format(for: match))
        return renderer.pdfData { context in
            var page = Page(context: context, footer: "Crick Routes scorecard · \(match.title) · made \(now.formatted(date: .abbreviated, time: .shortened))")
            page.begin()
            draw(match, on: &page)
            page.finish()
        }
    }

    private static func format(for match: Match) -> UIGraphicsPDFRendererFormat {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: "\(match.title) scorecard",
                               kCGPDFContextCreator as String: "Crick Routes"]
        return format
    }

    // MARK: Content

    private static func draw(_ match: Match, on page: inout Page) {
        page.text(match.title, .title)
        var meta = "\(MatchText.format(match.config)) · \(match.config.playersPerSide)-a-side · \(match.config.date.formatted(date: .long, time: .omitted))"
        if let venue = match.config.venue, !venue.isEmpty { meta += " · \(venue)" }
        page.text(meta, .small)
        if let rules = match.config.houseRulesSummary { page.text(rules, .small) }
        guard let state = try? match.state() else {
            page.text("This match's ball-by-ball record couldn't be read.", .body)
            return
        }
        page.text(match.headline(state), .heading)
        let edits = match.corrections.count
        if edits > 0 {
            page.text("Edited after scoring: \(edits) \(edits == 1 ? "change" : "changes"). Edited balls are marked \(editedMark); the change log is at the end.", .small)
        }
        let deliveries = match.deliveries()
        for (i, inn) in state.innings.enumerated() {
            page.gap(10)
            innings(inn, index: i, match: match, deliveries: deliveries.filter { $0.innings == i }, on: &page)
        }
        changeLog(match, on: &page)
    }

    private static func innings(_ inn: InningsState, index: Int, match: Match, deliveries: [Delivery], on page: inout Page) {
        let team = match.team(inn.battingTeam)?.name ?? inn.battingTeam.rawValue
        page.ensureSpace(90)
        page.text("\(team.uppercased()) \(MatchText.score(inn)) (\(inn.oversText) overs, run rate \(MatchText.rate(inn.runRate)))", .heading)
        if let target = inn.target { page.text("Target \(target)", .small) }

        let battingColumns: [Page.Column] = [.init(x: 0, width: 150), .init(x: 150, width: 200), .init(x: 350, width: 40, right: true),
                                             .init(x: 390, width: 40, right: true), .init(x: 430, width: 30, right: true),
                                             .init(x: 460, width: 30, right: true), .init(x: 490, width: 50, right: true)]
        page.row(["Batter", "", "R", "B", "4s", "6s", "SR"], battingColumns, bold: true)
        for line in inn.batting {
            page.row([match.name(of: line.player), MatchText.dismissal(line, in: match), "\(line.runs)\(line.isOut ? "" : "*")",
                      "\(line.balls)", "\(line.fours)", "\(line.sixes)", MatchText.strikeRate(line.strikeRate)], battingColumns)
        }
        page.row(["Extras", MatchText.extras(inn.extras), "\(inn.extras.total)", "", "", "", ""], battingColumns)
        page.row(["Total", "\(inn.wickets) wickets, \(inn.oversText) overs", "\(inn.runs)", "", "", "", ""], battingColumns, bold: true)
        if !inn.fallOfWickets.isEmpty {
            let fow = inn.fallOfWickets.map {
                "\($0.runs)-\($0.wicketNumber) (\(match.name(of: $0.batter)), \(oversText(legalBalls: $0.ballsIntoInnings, ballsPerOver: inn.ballsPerOver)))"
            }
            page.text("Fall of wickets: " + fow.joined(separator: ", "), .small)
        }

        page.gap(6)
        let bowlingColumns: [Page.Column] = [.init(x: 0, width: 190), .init(x: 190, width: 50, right: true), .init(x: 240, width: 40, right: true),
                                             .init(x: 280, width: 40, right: true), .init(x: 320, width: 40, right: true),
                                             .init(x: 360, width: 60, right: true), .init(x: 420, width: 120, right: true)]
        page.row(["Bowler", "O", "M", "R", "W", "Econ", "Extras"], bowlingColumns, bold: true)
        for line in inn.bowling where line.legalBalls > 0 || line.runsConceded > 0 {
            page.row([match.name(of: line.player), line.oversText, "\(line.maidens)", "\(line.runsConceded)", "\(line.wickets)",
                      MatchText.rate(line.economy), "\(line.wides) wd, \(line.noBalls) nb"], bowlingColumns)
        }

        guard !inn.overs.isEmpty else { return }
        page.gap(6)
        page.text("Over by over", .bold)
        for over in inn.overs {
            let balls = deliveries.filter { $0.over == over.number && !$0.ball.isRetirement }
            let chips = balls.map { MatchText.chip($0.ball) + ($0.isEdited ? editedMark : "") }.joined(separator: "  ")
            let bowler = match.name(of: over.bowler)
            page.text("Over \(over.number) (\(bowler)): \(chips)   = \(over.runs) runs\(over.wickets > 0 ? ", \(over.wickets) wkt" : "")", .small)
        }
    }

    private static func changeLog(_ match: Match, on page: inout Page) {
        let log = match.changeLog()
        guard !log.isEmpty else { return }
        page.gap(12)
        page.ensureSpace(60)
        page.text("Change log", .heading)
        for entry in log {
            var who = entry.correction.at.formatted(date: .abbreviated, time: .shortened)
            if let name = entry.correction.byName { who += " by \(name)" }
            page.text("\(entry.title) · \(who)", .bold)
            for change in entry.changes {
                page.text("\(change.what): \(change.from) → \(change.to)", .small, indent: 12)
            }
        }
    }

    // MARK: Layout

    /// A simple top-down layout: text and table rows, starting a new page when one is full.
    struct Page {
        enum Style {
            case title, heading, bold, body, small

            var font: UIFont {
                switch self {
                case .title: .boldSystemFont(ofSize: 18)
                case .heading: .boldSystemFont(ofSize: 12)
                case .bold: .boldSystemFont(ofSize: 9.5)
                case .body: .systemFont(ofSize: 10)
                case .small: .systemFont(ofSize: 9)
                }
            }
        }

        struct Column {
            var x: CGFloat
            var width: CGFloat
            var right = false
        }

        let context: UIGraphicsPDFRendererContext
        let footer: String
        let margin: CGFloat = 36
        var y: CGFloat = 0
        var number = 0

        init(context: UIGraphicsPDFRendererContext, footer: String) {
            self.context = context
            self.footer = footer
        }

        var width: CGFloat { MatchExportPDF.pageSize.width - margin * 2 }
        var bottom: CGFloat { MatchExportPDF.pageSize.height - margin - 16 }

        mutating func begin() {
            context.beginPage()
            number += 1
            y = margin
        }

        mutating func finish() { drawFooter() }

        mutating func ensureSpace(_ height: CGFloat) {
            if y + height > bottom {
                drawFooter()
                begin()
            }
        }

        mutating func gap(_ height: CGFloat) { y += height }

        mutating func text(_ string: String, _ style: Style, indent: CGFloat = 0) {
            let attributes = Self.attributes(style.font)
            let rect = CGRect(x: margin + indent, y: 0, width: width - indent, height: .greatestFiniteMagnitude)
            let height = ceil((string as NSString).boundingRect(with: rect.size, options: [.usesLineFragmentOrigin], attributes: attributes, context: nil).height)
            ensureSpace(height)
            (string as NSString).draw(with: CGRect(x: rect.minX, y: y, width: rect.width, height: height),
                                      options: [.usesLineFragmentOrigin], attributes: attributes, context: nil)
            y += height + 2
        }

        mutating func row(_ cells: [String], _ columns: [Column], bold: Bool = false) {
            let font: UIFont = bold ? .boldSystemFont(ofSize: 9) : .systemFont(ofSize: 9)
            let height = ceil(font.lineHeight) + 2
            ensureSpace(height)
            for (cell, column) in zip(cells, columns) {
                let style = NSMutableParagraphStyle()
                style.alignment = column.right ? .right : .left
                style.lineBreakMode = .byTruncatingTail
                var attributes = Self.attributes(font)
                attributes[.paragraphStyle] = style
                (cell as NSString).draw(in: CGRect(x: margin + column.x, y: y, width: column.width - 4, height: height), withAttributes: attributes)
            }
            y += height
        }

        private func drawFooter() {
            let text = "\(footer) · page \(number)   (\(MatchExportPDF.editedMark) = edited after scoring)"
            (text as NSString).draw(at: CGPoint(x: margin, y: MatchExportPDF.pageSize.height - margin),
                                    withAttributes: Self.attributes(.systemFont(ofSize: 7.5), color: .darkGray))
        }

        static func attributes(_ font: UIFont, color: UIColor = .black) -> [NSAttributedString.Key: Any] {
            [.font: font, .foregroundColor: color]
        }
    }
}
