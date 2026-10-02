import SwiftUI

/// A green / amber / red status chip for live checks (the camera's level, fps, steady and storage
/// chips). Colour is never alone: each status has its own symbol, and VoiceOver reads the word.
/// Sits on glass, so it reads over a camera preview; tap to act when `action` is given.
public struct CRStatusChip: View {
    public enum Status: Equatable {
        case good, fair, poor, unknown

        var symbol: String {
            switch self {
            case .good: "checkmark.circle.fill"
            case .fair: "exclamationmark.triangle.fill"
            case .poor: "xmark.octagon.fill"
            case .unknown: "circle.dashed"
            }
        }

        var tint: Color {
            switch self {
            case .good: CRColor.Contact.middled
            case .fair: CRColor.warning
            case .poor: CRColor.Contact.beaten
            case .unknown: CRColor.textSecondary
            }
        }

        var spoken: String {
            switch self {
            case .good: "good"
            case .fair: "check this"
            case .poor: "needs fixing"
            case .unknown: "checking"
            }
        }
    }

    let title: String
    let status: Status
    let action: (() -> Void)?

    public init(_ title: String, status: Status, action: (() -> Void)? = nil) {
        self.title = title; self.status = status; self.action = action
    }

    public var body: some View {
        if let action {
            Button(action: action) { label }
                .buttonStyle(.plain)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        } else {
            label
        }
    }

    private var label: some View {
        HStack(spacing: 5) {
            Image(systemName: status.symbol).foregroundStyle(status.tint).imageScale(.small)
            Text(title).foregroundStyle(CRColor.textPrimary).lineLimit(1)
        }
        .font(CRFont.caption)
        .padding(.horizontal, 10).frame(minHeight: 32)
        .crGlass(in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(status.spoken)")
    }
}
