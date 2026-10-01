import SwiftUI
import UIKit
import CRScoring
import CRDesign

/// The share-card preview (Cycle 1 #14): pick a card and a size, see the image, then Share opens
/// the system share sheet with the PNG. Nothing leaves the phone unless the user picks a
/// destination there. The controls and the "What's on the card" text follow Dynamic Type; the
/// image itself has fixed sizes.
struct ShareCardSheet: View {
    /// Cards to choose from for a given size (the innings card fits more rows on a story).
    let cards: (ShareCardSize) -> [ShareCardContent]
    /// Whether any player on these cards is shown by initials.
    var showsInitials = true
    @Environment(\.dismiss) private var dismiss
    @State private var size: ShareCardSize = .square
    @State private var selected = 0
    @State private var image: UIImage?
    @State private var shared: MatchExportMenu.SharedFile?
    @State private var failure: String?

    var body: some View {
        let options = cards(size)
        let card = options.indices.contains(selected) ? options[selected] : options.first
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: CRSpacing.m) {
                    if options.count > 1 {
                        choices(title: "Card", items: options.enumerated().map { ($0.offset, $0.element.eyebrow, nil) },
                                selected: selected, id: "shareCard.kind") { selected = $0 }
                    }
                    choices(title: "Size", items: ShareCardSize.allCases.enumerated().map { ($0.offset, $0.element.title, "\($0.element.detail) · \($0.element.pixelText)") },
                            selected: ShareCardSize.allCases.firstIndex(of: size) ?? 0, id: "shareCard.size") { size = ShareCardSize.allCases[$0] }
                    if let card {
                        preview(card)
                        details(card)
                    } else {
                        Text("There's nothing to put on a card yet.").font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    }
                }
                .padding(CRSpacing.m)
            }
            .background(CRColor.background)
            .navigationTitle("Share card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.accessibilityIdentifier("shareCard.cancel")
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button { if let card { share(card) } } label: {
                    Label("Share", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
                .buttonStyle(CRPrimaryButtonStyle())
                .disabled(card == nil || image == nil)
                .accessibilityIdentifier("shareCard.share")
                .padding(.horizontal, CRSpacing.m).padding(.vertical, CRSpacing.xs)
                .background(CRColor.background)
            }
            .task(id: RenderKey(card: card?.kind, size: size)) {
                image = card.flatMap { ShareCardRenderer.image($0, size: size) }
            }
            .sheet(item: $shared) { file in ActivitySheet(items: [file.url]).ignoresSafeArea() }
            .alert("Couldn't make the card", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(failure ?? "")
            }
        }
    }

    private struct RenderKey: Equatable {
        var card: ShareCardContent.Kind?
        var size: ShareCardSize
    }

    /// A row of choices that wraps into a column when it doesn't fit (large text).
    private func choices(title: String, items: [(Int, String, String?)], selected: Int, id: String,
                         pick: @escaping (Int) -> Void) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            CRMicroLabel(title)
            CRFitRow {
                ForEach(items, id: \.0) { index, label, detail in
                    let isOn = index == selected
                    Button { withAnimation(CRMotion.select) { pick(index) } } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(label).font(CRFont.callout.weight(.semibold))
                            if let detail { Text(detail).font(CRFont.caption).opacity(0.8) }
                        }
                        .multilineTextAlignment(.leading)
                        .foregroundStyle(isOn ? CRColor.onAccent : CRColor.textPrimary)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .frame(minHeight: 44, alignment: .leading)
                        .background(isOn ? CRColor.accent : CRColor.surface, in: RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous).stroke(CRColor.surfaceStroke, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                    .accessibilityIdentifier("\(id).\(id == "shareCard.size" ? ShareCardSize.allCases[index].rawValue : String(index))")
                }
            }
        }
    }

    private func preview(_ card: ShareCardContent) -> some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: CRRadius.chip, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: CRRadius.chip, style: .continuous).stroke(CRColor.surfaceStroke, lineWidth: 1))
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 200)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: size == .story ? 520 : 360)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Card preview, \(size.title), \(size.pixelText)")
        .accessibilityValue(card.summary.joined(separator: ". "))
        .accessibilityIdentifier("shareCard.preview")
    }

    private func details(_ card: ShareCardContent) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            Text(size.pixelText)
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                .accessibilityIdentifier("shareCard.pixelSize")
            CRMicroLabel("What's on the card")
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(card.summary.enumerated()), id: \.offset) { _, line in
                    Text(line).font(CRFont.callout).foregroundStyle(CRColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if showsInitials {
                Label("Players are shown by initials. Crick Routes doesn't record ages yet, so anyone could be under 18.",
                      systemImage: "person.badge.shield.checkmark")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, CRSpacing.xxs)
                    .accessibilityIdentifier("shareCard.initialsNote")
            }
            Text("Only the image is shared: no link, no contact details and no tracking.")
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func share(_ card: ShareCardContent) {
        do {
            shared = MatchExportMenu.SharedFile(url: try ShareCardRenderer.file(card, size: size))
        } catch {
            failure = "The image couldn't be saved (\(error.localizedDescription)). Free up some space on your phone and try again."
        }
    }
}

extension ShareCardSheet {
    /// The scorecard's cards: the match and each innings.
    init(match: Match) {
        self.init(cards: { ShareCardContent.scorecardCards(for: match, size: $0) },
                  showsInitials: ShareCardNames.initialsOnly.usesInitials(for: match.players.map(\.id)))
    }

    /// A player's best knock.
    init(bestKnock knock: BestKnock, player: PlayerID, matches: [Match]) {
        self.init(cards: { _ in ShareCardContent.bestKnockCard(knock, player: player, in: matches).map { [$0] } ?? [] },
                  showsInitials: !ShareCardNames.initialsOnly.mayShowFullName(player))
    }
}
