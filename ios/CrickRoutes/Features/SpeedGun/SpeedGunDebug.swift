import Foundation

/// `-speedGunDemo` (test launches only): the speed gun's live step opens without a camera, on live
/// mode's seeded stream (`LiveModeDebug`), so a UI test can check the bowler's HUD (`SpeedGunUITests`).
enum SpeedGunDebug {
    static var demo: Bool {
        #if DEBUG
        DataLocation.isTestLaunch && ProcessInfo.processInfo.arguments.contains("-speedGunDemo")
        #else
        false
        #endif
    }
}
