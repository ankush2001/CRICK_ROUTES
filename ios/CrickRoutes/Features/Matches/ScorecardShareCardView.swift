import SwiftUI
import UIKit
import CRScoring
import CRDesign

/// Draws a share card (Cycle 1 #14) at a fixed size.
///
/// **Theme:** always the dark *floodlit* theme (turf-black, chalk-white type), whatever the phone's
/// appearance, so a card looks the same to everyone in the group chat, matches the app's brand
/// and keeps high contrast on WhatsApp's light and dark backgrounds alike. Colours come from
/// `CRColor` resolved in dark mode. Volt isn't used: on a card nothing is "selected".
///
/// **Fixed sizes:** the image is the same at every text size, so fonts here are fixed point sizes
/// (not Dynamic Type), laid out at 360 pt wide and rendered at 3x (1080 px). The preview sheet
/// shows the card's text again at the reader's own text size.
struct ShareCardView: View {
    let content: ShareCardContent
    let size: ShareCardSize

    private var story: Bool { size == .story }
    private var isInnings: Bool { if case .innings = content.kind { true } else { false } }
    /// The innings card is the densest, so its match title stays on one line.
    private var titleSize: CGFloat { isInnings ? (story ? 22 : 17) : (story ? 30 : 20) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Spacer(minLength: story ? 14 : 8)
            switch content.kind {
            case .match: matchBody
            case .innings: inningsBody
            case .bestKnock: knockBody
            }
            Spacer(minLength: story ? 14 : 8)
            footer
        }
        // Stories keep clear of Instagram's own controls at the top and bottom.
        .padding(.horizontal, story ? 26 : 20)
        .padding(.top, story ? 56 : 18)
        .padding(.bottom, story ? 52 : 16)
        .frame(width: size.points.width, height: size.points.height, alignment: .topLeading)
        .background(background)
        .environment(\.colorScheme, .dark)
        .environment(\.dynamicTypeSize, .large)
    }

    // MARK: Frame

    private var background: some View {
        ZStack {
            LinearGradient(colors: [CRColor.background, CRColor.turf], startPoint: .top, endPoint: .bottom)
            // A faint boundary rope, bottom right.
            Circle()
                .stroke(CRColor.chalk.opacity(0.07), lineWidth: 1.5)
                .frame(width: size.points.width * 1.1)
                .offset(x: size.points.width * 0.45, y: size.points.height * 0.42)
        }
        .clipped()
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: story ? 6 : 3) {
            HStack(spacing: 6) {
                Text(content.eyebrow)
                    .font(.system(size: story ? 13 : 10, weight: .semibold)).tracking(0.8).textCase(.uppercase)
                    .foregroundStyle(CRColor.textSecondary)
                    .lineLimit(1).fixedSize()
                Spacer(minLength: 4)
                if content.isEdited { mark(ShareCardContent.editedMark, icon: "pencil", color: CRColor.warning) }
                if content.isExample { mark(ShareCardContent.exampleMark, icon: "wand.and.sparkles", color: CRColor.simulated) }
            }
            Text(content.title)
                .font(.system(size: titleSize, weight: .bold))
                .foregroundStyle(CRColor.textPrimary)
                .lineLimit(isInnings ? 1 : 2).minimumScaleFactor(0.6)
            Text(content.subtitle)
                .font(.system(size: story ? 14 : 11, weight: .medium))
                .foregroundStyle(CRColor.textSecondary)
                .lineLimit(1).minimumScaleFactor(0.7)
            if let rules = content.houseRules {
                Text(rules)
                    .font(.system(size: story ? 12 : 9, weight: .semibold))
                    .foregroundStyle(CRColor.warning)
                    .lineLimit(2).minimumScaleFactor(0.7)
            }
        }
    }

    private func mark(_ text: String, icon: String, color: Color) -> some View {
        Label(text, systemImage: icon)
            .font(.system(size: story ? 11 : 8.5, weight: .semibold)).textCase(.uppercase)
            .foregroundStyle(color)
            .lineLimit(1).fixedSize()
            .padding(.horizontal, story ? 8 : 6).padding(.vertical, story ? 4 : 2.5)
            .background(color.opacity(0.14), in: Capsule())
    }

    private var headline: some View {
        Text(content.headline)
            .font(.system(size: story ? 17 : 12.5, weight: .semibold))
            .foregroundStyle(CRColor.textPrimary)
            .lineLimit(2).minimumScaleFactor(0.7)
    }

    private var footer: some View {
        HStack(spacing: 5) {
            Image(systemName: "figure.cricket")
            Text(ShareCardContent.footer)
        }
        .font(.system(size: story ? 12 : 9, weight: .medium))
        .foregroundStyle(CRColor.textTertiary)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    // MARK: Match

    private var matchBody: some View {
        VStack(alignment: .leading, spacing: story ? 18 : 8) {
            headline
            ForEach(Array(content.innings.enumerated()), id: \.offset) { _, inn in
                VStack(alignment: .leading, spacing: story ? 8 : 4) {
                    inningsTotal(inn, big: story ? 40 : 26)
                    if !inn.batting.isEmpty {
                        performers(inn.batting.map { "\($0.name) \($0.score) (\($0.balls))" }, icon: "figure.cricket")
                    }
                    if !inn.bowling.isEmpty {
                        performers(inn.bowling.map { "\($0.name) \($0.figures) (\($0.overs))" }, icon: "circle.fill")
                    }
                }
                .padding(story ? 14 : 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(CRColor.surface.opacity(0.8), in: RoundedRectangle(cornerRadius: story ? 18 : 12, style: .continuous))
            }
        }
    }

    private func inningsTotal(_ inn: ShareCardContent.Innings, big: CGFloat, extras: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            RoundedRectangle(cornerRadius: 2).fill(ScoringTeam.color(hex: inn.teamColorHex))
                .frame(width: 4, height: big * 0.7)
            VStack(alignment: .leading, spacing: 1) {
                Text(inn.team).font(.system(size: story ? 18 : 13, weight: .semibold)).foregroundStyle(CRColor.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text("\(inn.overs) overs · RR \(inn.runRate)" + (extras ? " · extras \(inn.extras)" : ""))
                    .font(.system(size: story ? 12 : 9, weight: .medium)).foregroundStyle(CRColor.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer(minLength: 4)
            Text(inn.score).font(.system(size: big, weight: .bold, design: .rounded)).monospacedDigit()
                .foregroundStyle(CRColor.textPrimary)
        }
    }

    private func performers(_ items: [String], icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: story ? 9 : 6.5)).foregroundStyle(CRColor.textTertiary)
            Text(items.joined(separator: "  ·  "))
                .font(.system(size: story ? 14 : 10.5, weight: .medium)).monospacedDigit()
                .foregroundStyle(CRColor.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
    }

    // MARK: Innings

    private var inningsBody: some View {
        let inn = content.innings.first
        return VStack(alignment: .leading, spacing: story ? 8 : 6) {
            if let inn {
                inningsTotal(inn, big: story ? 40 : 28, extras: true)
                Text(content.headline)
                    .font(.system(size: story ? 13 : 9.5, weight: .medium)).foregroundStyle(CRColor.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                table(header: ["Batting", "R", "B", "4s", "6s", "SR"],
                      rows: inn.batting.map { [$0.name, $0.score, "\($0.balls)", "\($0.fours)", "\($0.sixes)", $0.strikeRate] },
                      more: inn.moreBatters)
                table(header: ["Bowling", "O", "M", "R", "W", "Econ"],
                      rows: inn.bowling.map { [$0.name, $0.overs, "\($0.maidens)", "\($0.runs)", "\($0.wickets)", $0.economy] },
                      more: inn.moreBowlers)
            }
        }
    }

    private func table(header: [String], rows: [[String]], more: Int) -> some View {
        let fontSize: CGFloat = story ? 12 : 10
        let widths: [CGFloat] = story ? [0, 40, 36, 32, 32, 48] : [0, 34, 30, 26, 26, 38]
        func row(_ cells: [String], bold: Bool, dim: Bool) -> some View {
            HStack(spacing: 0) {
                ForEach(Array(cells.enumerated()), id: \.offset) { i, cell in
                    Text(cell)
                        .font(.system(size: fontSize, weight: bold || i == 1 ? .semibold : .regular)).monospacedDigit()
                        .foregroundStyle(dim ? CRColor.textSecondary : CRColor.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: i == 0 ? .infinity : widths[i], alignment: i == 0 ? .leading : .trailing)
                }
            }
        }
        return VStack(alignment: .leading, spacing: story ? 3.5 : 3) {
            row(header, bold: true, dim: true)
            Rectangle().fill(CRColor.surfaceStroke).frame(height: 1)
            ForEach(Array(rows.enumerated()), id: \.offset) { _, cells in row(cells, bold: false, dim: false) }
            if more > 0 {
                Text("and \(more) more").font(.system(size: fontSize - 1, weight: .medium)).foregroundStyle(CRColor.textTertiary)
            }
        }
    }

    // MARK: Best knock

    @ViewBuilder
    private var knockBody: some View {
        if let knock = content.knock {
            let b = knock.batting
            let stats = VStack(alignment: .leading, spacing: story ? 8 : 6) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(b.score).font(.system(size: story ? 88 : 64, weight: .bold, design: .rounded)).monospacedDigit()
                        .foregroundStyle(CRColor.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Text("(\(b.balls))").font(.system(size: story ? 26 : 18, weight: .semibold, design: .rounded)).monospacedDigit()
                        .foregroundStyle(CRColor.textSecondary)
                }
                HStack(spacing: story ? 26 : 14) {
                    stat("\(b.fours)", "4s")
                    stat("\(b.sixes)", "6s")
                    stat(b.strikeRate, "Strike rate")
                }
            }
            VStack(alignment: .leading, spacing: story ? 12 : 8) {
                if story || knock.shots.isEmpty {
                    stats
                    if !knock.shots.isEmpty { wheel(knock).frame(maxWidth: .infinity) }
                } else {
                    HStack(alignment: .center, spacing: 10) {
                        stats
                        Spacer(minLength: 0)
                        wheel(knock)
                    }
                }
                headline
            }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(.system(size: story ? 26 : 19, weight: .bold, design: .rounded)).monospacedDigit()
                .foregroundStyle(CRColor.textPrimary)
            Text(label).font(.system(size: story ? 12 : 9, weight: .medium)).foregroundStyle(CRColor.textSecondary)
        }
    }

    private func wheel(_ knock: ShareCardContent.Knock) -> some View {
        let width: CGFloat = story ? 210 : 136
        return VStack(spacing: story ? 8 : 4) {
            FieldMapCanvas(hand: knock.hand, showLabels: story, shots: knock.shots)
                .frame(width: width, height: width / 0.92)
            HStack(spacing: story ? 12 : 7) {
                legendKey("1–3", runs: 1, boundary: false)
                legendKey("4", runs: 4, boundary: true)
                legendKey("6", runs: 6, boundary: true)
            }
            .font(.system(size: story ? 11 : 8, weight: .medium))
            .foregroundStyle(CRColor.textSecondary)
        }
    }

    private func legendKey(_ label: String, runs: Int, boundary: Bool) -> some View {
        let (color, width, _) = FieldMapCanvas.style(runs: runs, boundary: boundary)
        return HStack(spacing: 3) {
            Capsule().fill(color).frame(width: story ? 16 : 10, height: width)
            Text(label)
        }
    }
}

extension ScoringTeam {
    /// A team colour from "#RRGGBB" without a team (cards keep only the hex).
    static func color(hex: String) -> Color {
        ScoringTeam(id: TeamID("_"), name: "", shortName: "", colorHex: hex, playerIDs: []).color
    }
}

/// Renders cards to images and files for the share sheet.
@MainActor
enum ShareCardRenderer {
    /// The card as an image of exactly `size.pixels`.
    static func image(_ content: ShareCardContent, size: ShareCardSize) -> UIImage? {
        let renderer = ImageRenderer(content: ShareCardView(content: content, size: size))
        renderer.proposedSize = ProposedViewSize(size.points)
        renderer.scale = ShareCardSize.renderScale
        renderer.isOpaque = true
        return renderer.uiImage
    }

    /// Writes the card as a PNG to a temporary file named after the match, for the share sheet.
    static func file(_ content: ShareCardContent, size: ShareCardSize) throws -> URL {
        guard let data = image(content, size: size)?.pngData() else { throw RenderError.noImage }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Exports", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("\(content.fileName) \(size.rawValue).png")
        try data.write(to: url, options: .atomic)
        return url
    }

    enum RenderError: LocalizedError {
        case noImage
        var errorDescription: String? { "The image couldn't be drawn" }
    }
}
