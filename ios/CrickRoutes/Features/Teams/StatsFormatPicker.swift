import SwiftUI
import CRScoring
import CRDesign

/// "Standard only" (default) · "Box and house rules" · "All" (Cycle 2 #6). Career stats and
/// leaderboards never mix box or house-rule cricket into standard numbers silently: the picker
/// shows only once a house-rule match exists, and says what is counted.
struct StatsFormatPicker: View {
    @Binding var filter: StatsFormatFilter

    var body: some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: CRSpacing.xs) {
                    ForEach(StatsFormatFilter.allCases) { f in
                        CRChip(f.title, isOn: filter == f) { filter = f }
                            .accessibilityIdentifier("stats.filter.\(f.rawValue)")
                    }
                }
            }
            Text(Self.note(filter)).font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
        }
    }

    static func note(_ filter: StatsFormatFilter) -> String {
        switch filter {
        case .standardOnly: "Standard cricket only. Box and house-rule matches are counted separately."
        case .houseRules: "Box, gully and house-rule matches only."
        case .all: "Every match, standard and house rules together."
        }
    }

    /// Whether any stored match was played under house rules (otherwise the filters agree).
    static func isNeeded(_ matches: [Match]) -> Bool { matches.contains { $0.config.usesHouseRules } }
}
