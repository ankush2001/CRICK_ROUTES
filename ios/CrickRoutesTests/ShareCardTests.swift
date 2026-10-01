import Foundation
import Testing
import UIKit
import SwiftUI
import CRContract
import CRScoring
@testable import CrickRoutes

/// Share cards (Cycle 1 #14): the content matches the scorecard, players appear by initials,
/// edited and example matches are marked, the best knock is the career "Highest", and the
/// images have the exact pixel sizes.
@Suite("Share cards")
struct ShareCardTests {
    static let examples = ExampleData.make(now: Date(timeIntervalSince1970: 1_790_000_000))

    /// Home 6 (h1 4, 2, then dots), Away chase it 6 and 1 off h1, with the four and six placed.
    static func finishedWithShots() throws -> Match {
        var m = try TestMatch.started(id: "m_card", overs: 1, players: 2)
        var four = BallEvent.four
        four.shot = ShotPlacement(angleDeg: 60, distance: .boundary)
        for ball in [four, .runs(2), .dot, .dot, .dot, .dot] { try m.record(.ball(ball)) }
        try m.record(.startInnings(batting: TestMatch.away, striker: "a1", nonStriker: "a2", bowler: "h1"))
        var six = BallEvent.six
        six.shot = ShotPlacement(angleDeg: 300, distance: .boundary)
        try m.record(.ball(six))
        try m.record(.ball(.runs(1)))
        return m
    }

    /// Home bowled out: all eleven bat (a two, then a wicket every ball).
    static func allOut() throws -> Match {
        var m = try TestMatch.started(id: "m_allout", overs: 3, players: 11)
        var i = 0
        while let inn = try m.state().currentInnings, !inn.isComplete {
            let state = try m.state()
            switch state.prompt {
            case .newBatter: try m.record(.newBatter(state.yetToBat[0]))
            case .newBowler: try m.record(.newBowler(try #require(state.eligibleBowlers.last)))
            default:
                try m.record(.ball(i == 0 ? .runs(2) : .out(.bowled, try #require(state.striker))))
                i += 1
            }
        }
        return m
    }

    // MARK: Totals

    @Test func matchCardTotalsMatchTheScorecard() throws {
        for match in Self.examples.matches + [try Self.finishedWithShots()] {
            let state = try match.state()
            let card = ShareCardContent.matchCard(match, state: state)
            #expect(card.title == match.title)
            #expect(card.headline == match.headline(state))
            #expect(card.innings.count == state.innings.count)
            for (shown, inn) in zip(card.innings, state.innings) {
                #expect(shown.runs == inn.runs)
                #expect(shown.wickets == inn.wickets)
                #expect(shown.overs == inn.oversText)
                #expect(shown.extras == inn.extras.total)
                #expect(shown.team == match.team(inn.battingTeam)?.name)
                // Top two batters: the two highest scores by batters who faced a ball (or scored).
                let top = inn.batting.filter { $0.balls > 0 || $0.runs > 0 }.map(\.runs).sorted(by: >).prefix(2)
                #expect(shown.batting.map(\.runs) == Array(top))
                // Best bowler: the most wickets in that innings.
                #expect(shown.bowling.first?.wickets == inn.bowling.map(\.wickets).max())
            }
        }
    }

    @Test func inningsCardTotalsMatchTheScorecard() throws {
        for match in Self.examples.matches {
            let state = try match.state()
            for (i, inn) in state.innings.enumerated() {
                let card = ShareCardContent.inningsCard(match, state: state, index: i, size: .story)
                let shown = try #require(card.innings.first)
                #expect(card.kind == .innings(i))
                #expect(shown.score == "\(inn.runs)-\(inn.wickets)")
                #expect(shown.overs == inn.oversText)
                // A story has room for every batter: their runs plus extras make the total.
                #expect(shown.moreBatters == 0)
                #expect(shown.batting.map(\.runs) == inn.batting.map(\.runs))
                #expect(shown.batting.map(\.balls) == inn.batting.map(\.balls))
                #expect(shown.batting.map(\.runs).reduce(0, +) + shown.extras == inn.runs)
                #expect(shown.batting.map(\.notOut) == inn.batting.map { !$0.isOut })
                let bowled = inn.bowling.filter { $0.legalBalls > 0 || $0.runsConceded > 0 }
                // Bowlers in order, five on a story, then "and N more".
                #expect(shown.bowling.map(\.wickets) == bowled.prefix(5).map(\.wickets))
                #expect(shown.bowling.map(\.runs) == bowled.prefix(5).map(\.runsConceded))
                #expect(shown.bowling.count + shown.moreBowlers == bowled.count)
                #expect(shown.bowling.map(\.wickets).reduce(0, +) <= inn.wickets)

                // A square card shows the first six and counts the rest.
                let square = try #require(ShareCardContent.inningsCard(match, state: state, index: i, size: .square).innings.first)
                #expect(square.batting.count == min(6, inn.batting.count))
                #expect(square.batting.count + square.moreBatters == inn.batting.count)
                #expect(square.bowling.count + square.moreBowlers == bowled.count)
            }
        }
    }

    @Test func storyFitsAFullElevenWithFourBowlers() throws {
        let match = try Self.allOut()
        let state = try match.state()
        #expect(state.innings[0].batting.count == 11)
        let story = try #require(ShareCardContent.inningsCard(match, state: state, index: 0, size: .story).innings.first)
        #expect(story.batting.count == 11 && story.moreBatters == 0)
        #expect(story.bowling.count <= 4)
        #expect(story.batting.map(\.runs).reduce(0, +) + story.extras == state.innings[0].runs)
    }

    @Test func scorecardOffersTheMatchThenEachInnings() throws {
        let match = try Self.finishedWithShots()
        let cards = ShareCardContent.scorecardCards(for: match, size: .square)
        #expect(cards.map(\.kind) == [.match, .innings(0), .innings(1)])
        #expect(cards.map(\.eyebrow) == ["Match result", "1st innings", "2nd innings"])
        #expect(ShareCardContent.scorecardCards(for: TestMatch.make(), size: .square).isEmpty)
    }

    // MARK: Names

    @Test func playersAppearByInitialsOnEveryCard() throws {
        // No age or parent consent is recorded anywhere, so nobody may be named in full.
        for match in Self.examples.matches {
            let state = try match.state()
            var cards = ShareCardContent.scorecardCards(for: match, size: .story)
            for player in match.players {
                if let knock = BestKnock.best(for: player.id, in: [match]),
                   let card = ShareCardContent.bestKnockCard(knock, player: player.id, in: [match]) {
                    cards.append(card)
                }
            }
            #expect(cards.count > 3)
            let text = cards.flatMap(\.summary).joined(separator: "\n")
            for player in match.players {
                #expect(!text.contains(player.name), "\(player.name) appears in full")
            }
            let arjun = try #require(match.players.first { $0.name == "Arjun Mehta" })
            let line = ShareCardContent.inningsCard(match, state: state, index: state.innings.firstIndex { $0.batter(arjun.id) != nil } ?? 0,
                                                    size: .story, names: .initialsOnly)
            #expect(line.innings[0].batting.contains { $0.name == "AM" } || line.innings[0].bowling.contains { $0.name == "AM" })
        }
    }

    @Test func fullNamesOnlyWithARecordedAgeOrParentConsent() throws {
        let match = try Self.finishedWithShots()
        let h1 = PlayerID("h1")
        #expect(ShareCardNames.initialsOnly.name(h1, in: match) == "PH")
        #expect(ShareCardNames(isKnownAdult: { $0 == h1 }).name(h1, in: match) == "Player H1")
        #expect(ShareCardNames(hasParentConsent: { $0 == h1 }).name(h1, in: match) == "Player H1")
        #expect(ShareCardNames(isKnownAdult: { $0 == h1 }).name("a1", in: match) == "PA")
        // An unknown player is never shown by their internal ID.
        #expect(ShareCardNames.initialsOnly.name("p_unknown", in: match) == "?")
        #expect(ShareCardNames.initialsOnly.usesInitials(for: [h1]))
        #expect(!ShareCardNames(isKnownAdult: { _ in true }).usesInitials(for: [h1, "a1"]))
    }

    @Test func cardsCarryNoVenueOrScorerName() throws {
        var match = Self.examples.matches[0]
        let single = try #require(match.deliveries().first { $0.ball == .runs(1) })
        try match.correct(.ball(target: single.eventIndex, ball: .runs(3)),
                          by: "acc_1", byName: "Scorer Sam", at: Date(timeIntervalSince1970: 1_790_000_500))
        let cards = ShareCardContent.scorecardCards(for: match, size: .story)
        let text = cards.flatMap(\.summary).joined(separator: "\n")
        let venue = try #require(match.config.venue)
        #expect(!text.contains(venue))
        #expect(!text.contains("Scorer Sam"))
        #expect(!text.contains("http"))
    }

    // MARK: Marks

    @Test func editedMatchesAreMarked() throws {
        var match = try TestMatch.finished(id: "m_edit", awayWins: false)
        let before = ShareCardContent.scorecardCards(for: match, size: .square)
        let noneEditedBefore = before.allSatisfy { !$0.isEdited }
        #expect(noneEditedBefore)
        try match.correct(.ball(target: 2, ball: .runs(1)), by: "acc", byName: "Asha", at: Date(timeIntervalSince1970: 1_790_000_500))
        let cards = ShareCardContent.scorecardCards(for: match, size: .square)
        #expect(cards.count == 3)
        let allEdited = cards.allSatisfy(\.isEdited)
        #expect(allEdited)
        let allSayEdited = cards.allSatisfy { $0.summary.contains("Edited after scoring") }
        #expect(allSayEdited)
        let knock = try #require(BestKnock.best(for: "h1", in: [match]))
        #expect(ShareCardContent.bestKnockCard(knock, player: "h1", in: [match])?.isEdited == true)
    }

    @Test func exampleAndDemoDataAreLabelled() throws {
        let example = ShareCardContent.scorecardCards(for: Self.examples.matches[0], size: .square)
        #expect(!example.isEmpty)
        let exampleMarked = example.allSatisfy(\.isExample)
        #expect(exampleMarked)
        let exampleSaysSo = example.allSatisfy { $0.summary.contains("Example data") }
        #expect(exampleSaysSo)
        let demoMatch = try #require(MatchesDebug.demoMatch(id: "demo_done", chaseBalls: nil, stopAt: nil))
        let demo = ShareCardContent.scorecardCards(for: demoMatch, size: .square)
        #expect(!demo.isEmpty)
        let demoMarked = demo.allSatisfy(\.isExample)
        #expect(demoMarked)
        let real = ShareCardContent.scorecardCards(for: try Self.finishedWithShots(), size: .square)
        let realUnmarked = real.allSatisfy { !$0.isExample }
        #expect(realUnmarked)
        let footerLast = real.allSatisfy { $0.summary.last == "Scored with Crick Routes" }
        #expect(footerLast)
    }

    // MARK: Best knock

    @Test func bestKnockIsTheCareerHighest() throws {
        let matches = Self.examples.matches
        for player in Self.examples.players {
            let career = CareerStats.batting(player.id, in: matches)
            let knock = BestKnock.best(for: player.id, in: matches)
            guard career.innings > 0 else {
                #expect(knock == nil)
                continue
            }
            let best = try #require(knock)
            #expect(best.line.runs == career.highest, "\(player.name)")
            #expect(!best.line.isOut == career.highestNotOut, "\(player.name)")
        }
    }

    @Test func bestKnockTieBreak() throws {
        func knock(_ runs: Int, balls: Int, out: Bool, day: Double, match: String = "m") -> BestKnock {
            BestKnock(matchID: match, inningsIndex: 0,
                      line: BatterLine(player: "p", runs: runs, balls: balls, dismissal: out ? Wicket(kind: .bowled, batter: "p") : nil),
                      date: Date(timeIntervalSince1970: day * 86_400))
        }
        // Most runs first.
        #expect(knock(50, balls: 60, out: true, day: 1).ranksAbove(knock(49, balls: 20, out: false, day: 9)))
        // Same runs: not out first.
        #expect(knock(50, balls: 60, out: false, day: 1).ranksAbove(knock(50, balls: 20, out: true, day: 9)))
        // Same runs and status: fewer balls first.
        #expect(knock(50, balls: 30, out: true, day: 1).ranksAbove(knock(50, balls: 31, out: true, day: 9)))
        // Then the more recent match.
        #expect(knock(50, balls: 30, out: true, day: 9).ranksAbove(knock(50, balls: 30, out: true, day: 1)))
        // Then the match ID, so storage order never decides.
        #expect(knock(50, balls: 30, out: true, day: 1, match: "b").ranksAbove(knock(50, balls: 30, out: true, day: 1, match: "a")))

        // Through `best`: two identical 6* innings, the later match wins whatever the order.
        let early = try TestMatch.finished(id: "m_early", awayWins: false, date: Date(timeIntervalSince1970: 1_790_000_000))
        let late = try TestMatch.finished(id: "m_late", awayWins: false, date: Date(timeIntervalSince1970: 1_790_500_000))
        #expect(BestKnock.best(for: "h1", in: [early, late])?.matchID == "m_late")
        #expect(BestKnock.best(for: "h1", in: [late, early])?.matchID == "m_late")
        #expect(BestKnock.best(for: "h9", in: [early, late]) == nil)
    }

    @Test func bestKnockCardShowsTheInningsAndItsWagonWheel() throws {
        let match = try Self.finishedWithShots()
        let knock = try #require(BestKnock.best(for: "a1", in: [match]))
        let card = try #require(ShareCardContent.bestKnockCard(knock, player: "a1", in: [match]))
        let k = try #require(card.knock)
        #expect(card.title == "PA")
        #expect(k.batting.score == "7*")
        #expect(k.batting.balls == 2)
        #expect(k.batting.fours == 0 && k.batting.sixes == 1)
        #expect(k.batting.strikeRate == "350.0")
        #expect(k.opponent == "Home Club")
        #expect(card.subtitle == "v Home Club · " + match.config.date.formatted(date: .abbreviated, time: .omitted))
        #expect(k.shots.count == 1 && k.shots[0].runs == 6)
        #expect(card.headline == match.headline)
        #expect(card.headline.hasPrefix("Away Club won by"))

        // h1's 6* has one placed shot (the four); a batter with none gets no wheel.
        let h1Knock = try #require(BestKnock.best(for: "h1", in: [match]))
        let h1 = try #require(ShareCardContent.bestKnockCard(h1Knock, player: "h1", in: [match]))
        #expect(h1.knock?.shots.count == 1)
        let h2Knock = try #require(BestKnock.best(for: "h2", in: [match]))
        let h2 = try #require(ShareCardContent.bestKnockCard(h2Knock, player: "h2", in: [match]))
        #expect(h2.knock?.shots.isEmpty == true)
    }

    // MARK: Images

    @Test func imagesHaveExactPixelSizes() throws {
        let match = try Self.finishedWithShots()
        let knock = try #require(BestKnock.best(for: "a1", in: [match]))
        for size in ShareCardSize.allCases {
            var cards = ShareCardContent.scorecardCards(for: match, size: size)
            cards.append(try #require(ShareCardContent.bestKnockCard(knock, player: "a1", in: [match])))
            for card in cards {
                let image = try #require(ShareCardRenderer.image(card, size: size)?.cgImage)
                #expect(image.width == Int(size.pixels.width), "\(card.kind) \(size)")
                #expect(image.height == Int(size.pixels.height), "\(card.kind) \(size)")
            }
        }
        #expect(ShareCardSize.square.pixels == CGSize(width: 1080, height: 1080))
        #expect(ShareCardSize.story.pixels == CGSize(width: 1080, height: 1920))
    }

    /// The card always uses the dark floodlit theme, even when the app around it is light.
    @Test func cardThemeIsDarkInLightAndDarkMode() throws {
        let match = try Self.finishedWithShots()
        let card = try #require(ShareCardContent.scorecardCards(for: match, size: .square).first)
        func corner(_ scheme: ColorScheme) throws -> (r: Int, g: Int, b: Int) {
            let renderer = ImageRenderer(content: ShareCardView(content: card, size: .square).environment(\.colorScheme, scheme))
            renderer.proposedSize = ProposedViewSize(ShareCardSize.square.points)
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            var pixel = [UInt8](repeating: 0, count: 4)
            let context = try #require(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                                 space: CGColorSpaceCreateDeviceRGB(),
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            // The top-left pixel (CoreGraphics' origin is bottom-left).
            context.draw(image, in: CGRect(x: 0, y: -CGFloat(image.height - 1), width: CGFloat(image.width), height: CGFloat(image.height)))
            return (Int(pixel[0]), Int(pixel[1]), Int(pixel[2]))
        }
        let light = try corner(.light), dark = try corner(.dark)
        #expect(light == dark)
        #expect(max(light.r, light.g, light.b) < 40, "\(light)")
    }

    @Test func shareFileIsAPNGNamedAfterTheMatch() throws {
        let match = try Self.finishedWithShots()
        let card = try #require(ShareCardContent.scorecardCards(for: match, size: .story).first)
        let url = try ShareCardRenderer.file(card, size: .story)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(url.lastPathComponent == "\(MatchExport.fileName(for: match)) match card story.png")
        let image = try #require(UIImage(contentsOfFile: url.path)?.cgImage)
        #expect(image.width == 1080 && image.height == 1920)
    }

    /// Writes every card type for the PR when `CR_SHARE_CARD_SNAPSHOTS` names a folder
    /// (`TEST_RUNNER_CR_SHARE_CARD_SNAPSHOTS=<dir>` on the xcodebuild command line).
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CR_SHARE_CARD_SNAPSHOTS"] != nil))
    func writeSnapshots() throws {
        let folder = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["CR_SHARE_CARD_SNAPSHOTS"]))
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var match = Self.examples.matches[0]
        // Place a few shots on the top scorer's innings so the best-knock card shows a wheel.
        let state = try match.state()
        let (inningsIndex, top) = try #require(state.innings.enumerated().flatMap { i, inn in inn.batting.map { (i, $0) } }
            .max { $0.1.runs < $1.1.runs })
        let angles = [20, 70, 110, 160, 200, 250, 300, 340]
        var placed = 0
        for d in match.deliveries() where d.innings == inningsIndex && d.striker == top.player && d.ball.batRuns > 0 && d.ball.extra == nil {
            var ball = d.ball
            ball.shot = ShotPlacement(angleDeg: angles[placed % angles.count], distance: ball.isBoundary ? .boundary : (placed % 2 == 0 ? .inner : .outer))
            try match.correct(.ball(target: d.eventIndex, ball: ball), by: nil, byName: nil, at: match.config.date)
            placed += 1
        }
        let after = try match.state()
        let knock = try #require(BestKnock.best(for: top.player, in: [match]))
        let cards: [(String, ShareCardContent)] = [
            ("match", ShareCardContent.matchCard(match, state: after)),
            ("innings", ShareCardContent.inningsCard(match, state: after, index: 0, size: .square)),
            ("innings-story", ShareCardContent.inningsCard(match, state: after, index: 0, size: .story)),
            ("best-knock", try #require(ShareCardContent.bestKnockCard(knock, player: top.player, in: [match]))),
        ]
        for (name, card) in cards {
            for size in ShareCardSize.allCases where !(name == "innings" && size == .story) && !(name == "innings-story" && size == .square) {
                let data = try #require(ShareCardRenderer.image(card, size: size)?.jpegData(compressionQuality: 0.8))
                let label = name.replacingOccurrences(of: "-story", with: "")
                try data.write(to: folder.appendingPathComponent("\(label)-\(size.rawValue).jpg"))
            }
        }
        // A bowled-out XI (the densest innings card).
        let allOut = try Self.allOut()
        let allOutCard = ShareCardContent.inningsCard(allOut, state: try allOut.state(), index: 0, size: .story)
        try #require(ShareCardRenderer.image(allOutCard, size: .story)?.jpegData(compressionQuality: 0.6))
            .write(to: folder.appendingPathComponent("check-allout-story.jpg"))
        // Every example innings at both sizes, to check the densest ones fit (not for the PR).
        for (m, example) in Self.examples.matches.enumerated() {
            let state = try example.state()
            for i in state.innings.indices {
                for size in ShareCardSize.allCases {
                    let card = ShareCardContent.inningsCard(example, state: state, index: i, size: size)
                    let data = try #require(ShareCardRenderer.image(card, size: size)?.jpegData(compressionQuality: 0.6))
                    try data.write(to: folder.appendingPathComponent("check-m\(m)-i\(i)-\(size.rawValue).jpg"))
                }
            }
        }
    }
}
