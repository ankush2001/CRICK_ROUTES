import Foundation
import Testing
import CRDesign
import CRDomain
@testable import CrickRoutes

/// The opening screens (concept C) and the app icon: honest welcome copy, the promise reused
/// from its single source, first-launch-only pages, and the icon's three appearances.
@Suite("Welcome and app icon")
struct WelcomeTests {
    private static let repo = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    // MARK: Copy

    @Test func welcomeCopyMakesNoOverclaims() {
        let all = WelcomeText.all.joined(separator: " ").lowercased()
        for banned in ["accurate", "precise", "ai-powered", "pro-level", "100%", "unlimited", "upload", "simulated", "%"] {
            #expect(!all.contains(banned), "welcome says \"\(banned)\"")
        }
        // No measured numbers: the only digits are the promise's "0" numerals.
        let digits = all.filter(\.isNumber)
        #expect(digits.allSatisfy { $0 == "0" }, "welcome has a number: \(digits)")
    }

    @Test func videoAnalysisIsBetaAndBallTrackingIsComing() throws {
        let video = try #require(WelcomeText.features.first { $0.id == "video" })
        #expect(video.beta, "on-device analysis carries the Beta chip")
        #expect(!WelcomeText.features.contains { $0.id == "scoring" && $0.beta }, "scoring is not beta")
    }

    /// "Pitch map (length) · Beta": length only, with its calibration and no validation yet said
    /// plainly; speed is a beta range from the same video, and line is still coming.
    @Test func pitchMapIsLengthOnlyBetaSpeedIsABetaRangeAndLineIsComing() throws {
        let map = try #require(WelcomeText.features.first { $0.id == "pitchMap" })
        #expect(map.title == "Pitch map (length)")
        #expect(map.beta, "the pitch map carries the Beta chip")
        let body = map.body.lowercased()
        #expect(body.contains("calibration"), "length needs the tap calibration")
        #expect(body.contains("accuracy isn't checked yet"), "length isn't validated yet")
        #expect(body.contains("line is coming"))
        #expect(body.contains("speed") && body.contains("range") && body.contains("beta"), "speed is a beta range, never a bare number")
        // Nothing else on the page says the pitch map is still coming, or that it has line or speed.
        let rest = WelcomeText.features.filter { $0.id != "pitchMap" }.map(\.body).joined(separator: " ").lowercased()
        #expect(!rest.contains("pitch map") && !rest.contains("ball tracking"))
        #expect(!map.title.lowercased().contains("line") && !map.title.lowercased().contains("speed"))
    }

    @Test func promisePageReusesTheApprovedPromise() throws {
        // Every "0" line stands for a real promise point; the sheet uses those points' own words.
        let titles = try WelcomeText.zeros.map { zero in
            try #require(OurPromise.points.first { $0.id == zero.pointID }, "no promise point \(zero.pointID)").title
        }
        #expect(titles == ["No ads. Ever.", "Your stats, free forever.", "Your videos stay on your phone."])
        #expect(WelcomeText.promiseSummary == titles.joined(separator: " "))
        #expect(WelcomeText.promiseFooter == OurPromise.footer)

        // And those words are the approved copy in marketing/promise.md.
        let url = Self.repo.appending(path: "marketing/promise.md")
        guard let source = try? String(contentsOf: url, encoding: .utf8) else { return } // not readable from this host
        let flat = source.replacingOccurrences(of: "\n", with: " ")
        for title in titles { #expect(source.contains("**\(title)**"), "\(title) isn't in promise.md") }
        #expect(flat.contains(OurPromise.footer), "the footer is in promise.md")
    }

    // MARK: First launch only

    @Test func welcomePagesShowOnTheFirstLaunchOnly() {
        #expect(WelcomeGate.shouldShowPages(mode: .firstLaunch, seen: false))
        #expect(!WelcomeGate.shouldShowPages(mode: .firstLaunch, seen: true), "seen once, not again")
        #expect(!WelcomeGate.shouldShowPages(mode: .newAccount, seen: false), "adding a person skips them")

        withSandbox { sb in
            #expect(WelcomeGate.shouldShowPages(mode: .firstLaunch, in: sb.defaults))
            WelcomeGate.markSeen(in: sb.defaults)
            #expect(!WelcomeGate.shouldShowPages(mode: .firstLaunch, in: sb.defaults))
            #expect(sb.defaults.bool(forKey: WelcomeGate.seenKey))
        }
    }

    // MARK: Sign-in page

    /// CI, UI tests and builds without the Firebase config: the page is the hand-off as before.
    @Test func signInPageWithoutCloudIsTheLocalHandoffAsBefore() {
        #expect(WelcomeText.title(cloud: false) == "Set up your profile")
        #expect(WelcomeText.body(cloud: false) == WelcomeText.handoffBody)
        #expect(WelcomeText.body(cloud: false).contains("stored only on this phone"))
        #expect(WelcomeText.createProfileButton(cloud: false) == "Create your profile")
    }

    @Test func signInPageWithCloudSaysWhatSigningInDoes() {
        #expect(WelcomeText.title(cloud: true) == "Sign in")
        let body = WelcomeText.body(cloud: true).lowercased()
        #expect(body.contains("backs up"), "says what signing in is for")
        #expect(body.contains("stay on this phone"), "nothing moves off the phone")
        #expect(body.contains("videos stay on your phone"), "videos are never part of it")
        #expect(WelcomeText.createProfileButton(cloud: true).hasSuffix("on this phone"))
        #expect(WelcomeText.signInLocalNote.contains("no email or phone number needed"))
    }

    @Test func aCloudSignInThatMadeAnAccountGoesOnToTheProfile() {
        #expect(OnboardingRoute.afterCloudSignIn(.createAccount(displayName: "Sam Carter")) == .completeProfile)
        #expect(OnboardingRoute.afterCloudSignIn(.signInExisting("acc_sam")) == .enterApp, "already set up on this phone")
        #expect(OnboardingRoute.afterCloudSignIn(.linkCurrent("acc_sam")) == .enterApp)
    }

    @Test func cloudButtonsShowOnlyWithCloudSignIn() {
        withSandbox { sb in
            #expect(!CloudSignInRow.isAvailable(sb.auth()), "local-only builds hide the cloud buttons")
            let cloud = FirebaseAuthService(local: sb.auth(), backend: FakeCloudBackend(user: CloudUser(uid: "u", provider: .google)),
                                            linkStore: CloudLinkStore(base: sb.root))
            #expect(CloudSignInRow.isAvailable(cloud))
        }
    }

    // MARK: Design system

    @Test func staggeredEntranceIsShortAndCapped() {
        #expect(CRMotion.staggerDelay(0) == 0)
        #expect(CRMotion.staggerDelay(-3) == 0)
        #expect(CRMotion.staggerDelay(1) == CRMotion.staggerStep)
        #expect(CRMotion.staggerDelay(3) > CRMotion.staggerDelay(2), "top to bottom")
        #expect(CRMotion.staggerDelay(100) == CRMotion.staggerCap)
        #expect(CRMotion.staggerCap <= 0.5, "nobody waits long for the buttons")
    }

    @Test func stripProgressReadsAsPageOfCount() {
        #expect(CRStripProgress.accessibilityValue(page: 0, count: 3) == "1 of 3")
        #expect(CRStripProgress.accessibilityValue(page: 2, count: 3) == "3 of 3")
        #expect(CRStripProgress.accessibilityValue(page: 7, count: 3) == "3 of 3", "clamped")
        #expect(CRStripProgress.accessibilityValue(page: -1, count: 0) == "1 of 1")
    }

    // MARK: App icon

    @Test func appIconHasTheNormalDarkAndTintedAppearances() throws {
        let set = Self.repo.appending(path: "ios/CrickRoutes/Assets.xcassets/AppIcon.appiconset")
        guard let data = try? Data(contentsOf: set.appending(path: "Contents.json")) else { return }
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let images = try #require(json["images"] as? [[String: Any]])
        var byAppearance: [String: String] = [:]
        for image in images {
            let appearance = (image["appearances"] as? [[String: String]])?.first?["value"] ?? "any"
            byAppearance[appearance] = image["filename"] as? String
            #expect(image["size"] as? String == "1024x1024")
        }
        #expect(Set(byAppearance.keys) == ["any", "dark", "tinted"])
        for file in byAppearance.values {
            #expect(FileManager.default.fileExists(atPath: set.appending(path: file).path), "\(file) is missing")
        }
    }
}
