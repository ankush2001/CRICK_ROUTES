import SwiftUI
import CRDesign

/// "Our promise" (idea #13, DECISIONS.md): no ads, your own stats free forever. Words from
/// marketing/promise.md; each line must stay true of the app, so re-check them when it changes.
/// Plain on purpose: no accuracy claim until the evaluation set (#1) reports one.
enum OurPromise {
    static let headline = "Our promise to you"
    static let intro = "Crick Routes is built for players, not advertisers."

    struct Point: Identifiable {
        let id: String
        let symbol: String
        let title: String
        let body: String
    }

    static let points: [Point] = [
        Point(id: "noAds", symbol: "nosign", title: "No ads. Ever.",
              body: "There are no ads in Crick Routes, and no advertising or tracking code inside the app."),
        Point(id: "freeStats", symbol: "chart.bar", title: "Your stats, free forever.",
              body: "Scoring your matches, your scorecards and your career stats will always be free."),
        Point(id: "videos", symbol: "iphone", title: "Your videos stay on your phone.",
              body: "Analysis runs on your iPhone. Your videos leave it only if you choose to share, save or export them."),
        Point(id: "honest", symbol: "gauge.with.dots.needle.33percent", title: "Honest numbers.",
              body: "Every measured number shows how sure we are and how many balls it's based on. If we can't measure something, we say \"not measurable\" instead of guessing. Example data is always labelled."),
        Point(id: "yourData", symbol: "square.and.arrow.up", title: "Your data, your call.",
              body: "Export your scorecards as PDF or CSV, and delete your account and its data from the app at any time."),
    ]

    static let footer = "Analysis is in beta. We'll tell you here if anything in this promise ever changes, and the \"free forever\" part won't."
}

struct OurPromiseScreen: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.l) {
                VStack(alignment: .leading, spacing: CRSpacing.xs) {
                    Text(OurPromise.headline).font(CRFont.title).foregroundStyle(CRColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(OurPromise.intro).font(CRFont.body).foregroundStyle(CRColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: CRSpacing.m) {
                    ForEach(OurPromise.points) { point in
                        HStack(alignment: .top, spacing: CRSpacing.s) {
                            Image(systemName: point.symbol)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(CRColor.textSecondary)
                                .frame(width: 28)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(point.title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                                Text(point.body).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .crCard()
                Text(OurPromise.footer).font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(CRSpacing.m)
        }
        .background(CRColor.background)
        .navigationTitle("Our promise")
        .navigationBarTitleDisplayMode(.inline)
    }
}
