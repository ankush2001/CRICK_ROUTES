import SwiftUI
import CRDesign

/// A calm in-page notice for something that went wrong outside the user's control (an
/// unreadable file, a failed save): what happened, what to do, and a way to dismiss it.
struct StatusBanner: View {
    let title: String
    let message: String
    var dismiss: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: CRSpacing.s) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(CRColor.warning)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                Text(message).font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if let dismiss {
                Button(action: dismiss) {
                    Image(systemName: "xmark").font(CRFont.caption.weight(.bold))
                        .foregroundStyle(CRColor.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss")
                .padding(.top, -12).padding(.trailing, -12)
            }
        }
        .padding(CRSpacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CRColor.warning.opacity(0.12), in: RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous).stroke(CRColor.warning.opacity(0.4), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

extension ScoringStore {
    /// The store's load or save problem as a banner, if there is one.
    @ViewBuilder var issueBanner: some View {
        if let saveError {
            StatusBanner(title: "Couldn't save", message: saveError) { self.dismissSaveError() }
        }
        if let loadError {
            StatusBanner(title: "Some saved data couldn't be read", message: loadError) { self.dismissLoadError() }
        }
    }
}
