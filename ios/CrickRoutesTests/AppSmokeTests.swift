import Foundation
import Testing
import CRContract
import CRScoring
@testable import CrickRoutes

/// Proves the unit-test target is wired up: hosted in the app (so `Bundle.main` is the app,
/// with the bundled contract), `@testable` access to app code, and package modules visible.
@Suite("App test target smoke")
struct AppSmokeTests {
    @Test func bundledContractIsReachableFromTheHostApp() throws {
        let result = try AnalysisResult.decode(from: BundledContract.fixture("session-nets-pace-rhb"))
        #expect(result.deliveries.count == 84)
    }

    @Test func appAndPackageTypesAreUsable() {
        let id: PlayerID = "p1"
        #expect(id.rawValue == "p1")
        #expect(AppTab(rawValue: "matches") == .matches)
    }
}
