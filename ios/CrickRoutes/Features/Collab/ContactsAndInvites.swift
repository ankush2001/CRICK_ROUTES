import SwiftUI
import Contacts
import ContactsUI
import MessageUI
import CRDesign

/// A person picked from Contacts: only the one contact and number the user tapped.
struct PickedContact: Equatable {
    var name: String
    var phone: String
}

/// Presents `CNContactPickerViewController`, which runs out of process and grants access to the
/// picked contact only, so no Contacts permission is needed. Attach with `.background(...)`.
struct ContactPickerPresenter: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let onPick: (PickedContact) -> Void

    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ host: UIViewController, context: Context) {
        context.coordinator.parent = self
        guard isPresented, !context.coordinator.presenting else { return }
        context.coordinator.presenting = true
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        picker.displayedPropertyKeys = [CNContactPhoneNumbersKey]
        picker.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0")
        // One number: picked straight away. Several: the user taps the one to use.
        picker.predicateForSelectionOfContact = NSPredicate(format: "phoneNumbers.@count == 1")
        // Present from the top of the stack: the host may sit inside a sheet or a list row.
        DispatchQueue.main.async {
            guard let top = Self.topController(from: host) else {
                context.coordinator.presenting = false
                isPresented = false
                return
            }
            top.present(picker, animated: true)
        }
    }

    static func topController(from host: UIViewController) -> UIViewController? {
        var top = host.view.window?.rootViewController
            ?? UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed { top = presented }
        return top
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, @preconcurrency CNContactPickerDelegate {
        var parent: ContactPickerPresenter
        var presenting = false
        init(parent: ContactPickerPresenter) { self.parent = parent }

        @MainActor func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            let phone = contact.phoneNumbers.first { $0.label == CNLabelPhoneNumberMobile || $0.label == CNLabelPhoneNumberiPhone }
                ?? contact.phoneNumbers.first
            finish(contact, phone?.value.stringValue)
        }

        @MainActor func contactPicker(_ picker: CNContactPickerViewController, didSelect contactProperty: CNContactProperty) {
            finish(contactProperty.contact, (contactProperty.value as? CNPhoneNumber)?.stringValue)
        }

        @MainActor func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
            presenting = false
            parent.isPresented = false
        }

        @MainActor private func finish(_ contact: CNContact, _ phone: String?) {
            presenting = false
            parent.isPresented = false
            let name = CNContactFormatter.string(from: contact, style: .fullName) ?? ""
            guard let phone, !name.isEmpty || !phone.isEmpty else { return }
            parent.onPick(PickedContact(name: name.isEmpty ? phone : name, phone: PhoneNumber.clean(phone)))
        }
    }
}

// MARK: - Invites

enum InviteText {
    static let appLink = "https://crickroutes.app"

    static func message(to name: String, team: String?) -> String {
        let first = name.split(separator: " ").first.map(String.init) ?? name
        let what = team.map { "I've added you to \($0) on Crick Routes" } ?? "I've added you on Crick Routes"
        return "Hi \(first), \(what): we score our matches ball by ball there, and your runs and wickets build your stats. Get the app: \(appLink)"
    }
}

/// Who to invite. Identifiable for `.sheet(item:)`.
struct InviteTarget: Identifiable, Equatable {
    var id: String
    var name: String
    var phone: String?
    var team: String?
}

/// An SMS draft when this device can text (the user taps Send), otherwise the share sheet
/// with the same message. The app never sends anything itself.
struct InviteSheet: View {
    let target: InviteTarget
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let message = InviteText.message(to: target.name, team: target.team)
        if MFMessageComposeViewController.canSendText(), let phone = target.phone {
            MessageComposer(recipients: [phone], body: message) { dismiss() }
                .ignoresSafeArea()
        } else {
            NavigationStack {
                VStack(alignment: .leading, spacing: CRSpacing.m) {
                    Text(message)
                        .font(CRFont.body).foregroundStyle(CRColor.textPrimary)
                        .padding(CRSpacing.m)
                        .background(CRColor.surface, in: RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous))
                    Text(target.phone.map { "Send it to \($0) from Messages, WhatsApp or any app. You press Send; Crick Routes never sends messages itself." }
                         ?? "Send it from Messages, WhatsApp or any app. You press Send; Crick Routes never sends messages itself.")
                        .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    ShareLink(item: message) { Label("Share invite", systemImage: "square.and.arrow.up") }
                        .buttonStyle(CRPrimaryButtonStyle())
                    Spacer()
                }
                .padding(CRSpacing.m)
                .background(CRColor.background)
                .navigationTitle("Invite \(target.name)")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() }.tint(CRColor.textPrimary) }
                }
            }
            .tint(CRColor.accent)
            .presentationDetents([.medium, .large])
        }
    }
}

/// `MFMessageComposeViewController` pre-filled; the user reviews and taps Send.
struct MessageComposer: UIViewControllerRepresentable {
    let recipients: [String]
    let body: String
    let onFinish: () -> Void

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let vc = MFMessageComposeViewController()
        vc.recipients = recipients
        vc.body = body
        vc.messageComposeDelegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: MFMessageComposeViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, @preconcurrency MFMessageComposeViewControllerDelegate {
        let onFinish: () -> Void
        init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }

        @MainActor func messageComposeViewController(_ controller: MFMessageComposeViewController, didFinishWith result: MessageComposeResult) {
            onFinish()
        }
    }
}
