import Foundation
import os
import UIKit
import FirebaseCore
import FirebaseAuth
import FirebaseFirestore
import GoogleSignIn

/// The only file that calls the Firebase and Google sign-in SDKs. Created by `CloudSetup` only
/// when `GoogleService-Info.plist` is in the app and this isn't a test launch; otherwise it's
/// never touched and Firebase is never started.
final class FirebaseCloudBackend: CloudAuthBackend {
    private let auth: Auth

    private init(auth: Auth) {
        self.auth = auth
    }

    /// Starts Firebase from the config file and sets up Google sign-in. `nil` if the file can't
    /// be read (the app then runs local-only).
    static func start(configFile: URL) -> FirebaseCloudBackend? {
        if FirebaseApp.app() == nil {
            guard let options = FirebaseOptions(contentsOfFile: configFile.path) else {
                CloudLog.setup.error("\(configFile.lastPathComponent, privacy: .public) couldn't be read. Running local-only.")
                return nil
            }
            FirebaseApp.configure(options: options)
        }
        guard let clientID = FirebaseApp.app()?.options.clientID else {
            CloudLog.setup.error("The Firebase config has no CLIENT_ID (download it after enabling Google sign-in). Running local-only.")
            return nil
        }
        GIDSignIn.sharedInstance.configuration = GIDConfiguration(clientID: clientID)
        CloudSetup.urlHandler = { url in
            GIDSignIn.sharedInstance.handle(url) || Auth.auth().canHandle(url)
        }
        return FirebaseCloudBackend(auth: Auth.auth())
    }

    var currentUser: CloudUser? { auth.currentUser.map(Self.cloudUser) }

    // MARK: Google

    func signInWithGoogle() async throws -> CloudUser {
        let signedIn = try await auth.signIn(with: try await googleCredential())
        return Self.cloudUser(signedIn.user)
    }

    /// Google's sign-in sheet, as a Firebase credential.
    private func googleCredential() async throws -> AuthCredential {
        guard let presenter = Self.topViewController() else { throw CloudAuthError.unknown("no window") }
        let result = try await GIDSignIn.sharedInstance.signIn(withPresenting: presenter)
        guard let idToken = result.user.idToken?.tokenString else { throw CloudAuthError.unknown("no id token") }
        return GoogleAuthProvider.credential(withIDToken: idToken, accessToken: result.user.accessToken.tokenString)
    }

    // MARK: Phone (behind `CloudSetup.phoneSignInEnabled`)

    /// Without push notifications (the free Apple team has no APNs), Firebase checks the app
    /// with a reCAPTCHA page instead, which returns through the `app-…` URL type.
    func sendPhoneCode(to phoneNumber: String) async throws -> String {
        try await PhoneAuthProvider.provider(auth: auth).verifyPhoneNumber(phoneNumber, uiDelegate: nil)
    }

    func verifyPhoneCode(verificationID: String, code: String) async throws -> CloudUser {
        let credential = PhoneAuthProvider.provider(auth: auth).credential(withVerificationID: verificationID,
                                                                             verificationCode: code)
        let signedIn = try await auth.signIn(with: credential)
        return Self.cloudUser(signedIn.user)
    }

    // MARK: Sign out and delete

    func signOut() throws {
        GIDSignIn.sharedInstance.signOut()
        try auth.signOut()
    }

    /// Deletes the user's synced matches (with their line-ups), teams and players, then
    /// `users/{uid}/private/*` and `users/{uid}` (the rules let only the owner do it), then the
    /// Firebase user. Event documents are kept by the rules (append-only); once their match is
    /// gone nobody can read them. See firebase/README.md "Deleting data".
    ///
    /// Firebase deletes a user only shortly after they signed in (`requiresRecentLogin`). That's
    /// settled *before* anything is deleted: otherwise the cloud data would go and then the last
    /// step be refused, leaving the account in place while the app says "nothing has been
    /// deleted yet". A Google user who signed in a while ago sees Google's sign-in again first;
    /// cancelling it deletes nothing.
    func deleteCurrentUser() async throws {
        guard let user = auth.currentUser else { throw CloudAuthError.needsRecentSignIn }
        if !Self.signedInRecently(user) {
            guard !user.providerData.contains(where: { $0.providerID == PhoneAuthProviderID }) else {
                throw CloudAuthError.needsRecentSignIn  // phone sign-in: no re-check flow here yet
            }
            CloudLog.auth.notice("Deleting the cloud account: asking for a fresh Google sign-in first")
            _ = try await user.reauthenticate(with: try await googleCredential())
        }
        try await SyncCloudCleanup.deleteOwnedData(uid: user.uid, remote: FirestoreSyncRemote())
        let userDoc = Firestore.firestore().collection("users").document(user.uid)
        let privateDocs = try await userDoc.collection("private").getDocuments()
        for doc in privateDocs.documents { try await doc.reference.delete() }
        try await userDoc.delete()
        try await user.delete()
        GIDSignIn.sharedInstance.signOut()
    }

    // MARK: Helpers

    /// Signed in within the last 4 minutes (Firebase's limit for deleting is about 5). If the
    /// SDK has no date, this says no, which only costs an extra sign-in sheet.
    private static func signedInRecently(_ user: User, now: Date = Date()) -> Bool {
        guard let last = user.metadata.lastSignInDate else { return false }
        return now.timeIntervalSince(last) < 4 * 60
    }

    private static func cloudUser(_ user: User) -> CloudUser {
        let provider: CloudProvider = user.providerData.contains { $0.providerID == PhoneAuthProviderID } ? .phone : .google
        return CloudUser(uid: user.uid, provider: provider, displayName: user.displayName,
                         email: user.email, phoneNumber: user.phoneNumber)
    }

    private static func topViewController() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive } ?? UIApplication.shared.connectedScenes.first as? UIWindowScene
        var top = scene?.windows.first { $0.isKeyWindow }?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}
