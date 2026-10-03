import Foundation
import CoreMotion
import Observation

/// One live check in the camera view: green / amber / red, or unknown while there's no reading.
/// Advisory only: nothing here ever stops recording (docs/HOW_TO_RECORD.md §10).
struct RecordingCheck: Identifiable, Equatable {
    enum Kind: String { case stumps, level, frameRate, steady, storage }
    enum Level: Int, Comparable {
        case good, fair, poor
        static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    }

    let kind: Kind
    /// `nil` while there's nothing to judge yet (no motion data, no camera format).
    let level: Level?
    let text: String
    /// One line telling the player what to do; `nil` when the check is green.
    let fix: String?

    var id: Kind { kind }
}

// MARK: - The maths, kept pure so it's unit-tested

enum LevelCheck {
    /// Green within ±2°, amber to ±5°, red beyond (HOW_TO_RECORD.md §10; Ravi and Kenji may retune).
    static let goodDegrees = 2.0
    static let fairDegrees = 5.0

    /// How far the picture's horizon is tilted, in degrees, from Core Motion's gravity vector
    /// (device frame: x right, y up, z out of the screen). Works in portrait and landscape: the
    /// angle is measured from whichever upright orientation is nearest. `nil` when the phone is
    /// pointing mostly at the sky or the ground, where the horizon isn't defined.
    static func tiltDegrees(gravityX x: Double, y: Double, z: Double) -> Double? {
        let planar = (x * x + y * y).squareRoot()
        guard planar >= 0.5, planar >= abs(z) * 0.5 else { return nil }
        let angle = atan2(x, -y) * 180 / .pi      // 0 upright portrait, ±90 landscape, 180 upside down
        return remainder(angle, 90)               // -45...45 from the nearest upright orientation
    }

    static func level(tilt: Double?) -> RecordingCheck.Level? {
        guard let tilt else { return nil }
        let t = abs(tilt)
        return t <= goodDegrees ? .good : (t <= fairDegrees ? .fair : .poor)
    }

    static func check(tilt: Double?) -> RecordingCheck {
        guard let tilt, let level = level(tilt: tilt) else {
            return RecordingCheck(kind: .level, level: nil, text: "Level", fix: "Point the phone at the pitch to check it's level.")
        }
        let degrees = Int(abs(tilt).rounded())
        return level == .good
            ? RecordingCheck(kind: .level, level: .good, text: "Level", fix: nil)
            : RecordingCheck(kind: .level, level: level, text: "Tilted \(degrees)°",
                             fix: "Straighten the phone until the creases look upright.")
    }
}

enum FrameRateCheck {
    static func check(fps: Double?) -> RecordingCheck {
        guard let fps, fps > 0 else { return RecordingCheck(kind: .frameRate, level: nil, text: "fps", fix: nil) }
        let n = Int(fps.rounded())
        // Formats report 240 or 239.98; allow a hair under.
        if fps >= 239 { return RecordingCheck(kind: .frameRate, level: .good, text: "\(n) fps", fix: nil) }
        if fps >= 119 {
            return RecordingCheck(kind: .frameRate, level: .fair, text: "\(n) fps",
                                  fix: "240 fps isn't available here, so balls are timed less finely.")
        }
        return RecordingCheck(kind: .frameRate, level: .poor, text: "\(n) fps",
                              fix: "No slow-mo: batting still works, but ball timing won't be measurable.")
    }
}

enum SteadyCheck {
    /// Rotation faster than this (rad/s) counts as moving.
    static let movingRate = 0.15
    /// The phone must stay below it this long (s) before it counts as still.
    static let settleSeconds: TimeInterval = 1.0

    static func check(isSteady: Bool?) -> RecordingCheck {
        switch isSteady {
        case nil: RecordingCheck(kind: .steady, level: nil, text: "Steady", fix: nil)
        case true?: RecordingCheck(kind: .steady, level: .good, text: "Steady", fix: nil)
        case false?: RecordingCheck(kind: .steady, level: .poor, text: "Moving",
                                    fix: "Put the phone on a tripod or stand and let go of it.")
        }
    }
}

enum StorageCheck {
    static let goodBytes: Int64 = 3_000_000_000
    static let fairBytes: Int64 = 1_000_000_000

    static func check(freeBytes: Int64?) -> RecordingCheck {
        guard let free = freeBytes else { return RecordingCheck(kind: .storage, level: nil, text: "Storage", fix: nil) }
        let text = "\(ByteCountFormatter.string(fromByteCount: free, countStyle: .file)) free"
        if free >= goodBytes { return RecordingCheck(kind: .storage, level: .good, text: text, fix: nil) }
        if free >= fairBytes {
            return RecordingCheck(kind: .storage, level: .fair, text: text,
                                  fix: "240 fps uses about 0.5 GB a minute. Stop between overs.")
        }
        return RecordingCheck(kind: .storage, level: .poor, text: text,
                              fix: "Under 1 GB left. Free up space for more than a minute or two.")
    }
}

enum StumpsCheck {
    /// A manual tick for now; detection comes with the ball tracker.
    static func check(confirmed: Bool) -> RecordingCheck {
        confirmed
            ? RecordingCheck(kind: .stumps, level: .good, text: "Both stumps", fix: nil)
            : RecordingCheck(kind: .stumps, level: .fair, text: "Stumps?",
                             fix: "Frame both sets of stumps, then tap \"Stumps?\" to confirm.")
    }
}

// MARK: - Motion

struct MotionSample: Equatable {
    var gravity: (x: Double, y: Double, z: Double)
    /// Gyro rotation rate in rad/s.
    var rotationRate: (x: Double, y: Double, z: Double)
    /// Seconds, any monotonic clock.
    var time: TimeInterval

    var rotationSpeed: Double {
        (rotationRate.x * rotationRate.x + rotationRate.y * rotationRate.y + rotationRate.z * rotationRate.z).squareRoot()
    }

    static func == (a: Self, b: Self) -> Bool {
        a.gravity == b.gravity && a.rotationRate == b.rotationRate && a.time == b.time
    }
}

/// Where gravity and gyro readings come from: Core Motion on a phone, a fake in tests.
protocol MotionSource: AnyObject {
    func start(_ onSample: @escaping (MotionSample) -> Void)
    func stop()
}

final class DeviceMotionSource: MotionSource {
    private let manager = CMMotionManager()

    func start(_ onSample: @escaping (MotionSample) -> Void) {
        guard manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 15
        manager.startDeviceMotionUpdates(to: .main) { motion, _ in
            guard let motion else { return }
            onSample(MotionSample(gravity: (motion.gravity.x, motion.gravity.y, motion.gravity.z),
                                  rotationRate: (motion.rotationRate.x, motion.rotationRate.y, motion.rotationRate.z),
                                  time: motion.timestamp))
        }
    }

    func stop() { manager.stopDeviceMotionUpdates() }
}

enum DiskSpace {
    /// Free space the system would give the app for a recording.
    nonisolated static func free() -> Int64? {
        let values = try? URL(fileURLWithPath: NSHomeDirectory())
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage
    }
}

// MARK: - The live model behind the camera chips

@Observable
final class RecordingChecks {
    private(set) var tilt: Double?
    /// `nil` until the first motion reading.
    private(set) var isSteady: Bool?
    private(set) var freeBytes: Int64?
    private(set) var fps: Double?
    /// "Both stumps visible": the player's own tick until the tracker can see them.
    var stumpsConfirmed = false

    @ObservationIgnored private let motion: any MotionSource
    @ObservationIgnored private let freeSpace: () -> Int64?
    @ObservationIgnored private var lastMoved: TimeInterval?
    @ObservationIgnored private var firstSample: TimeInterval?

    init(motion: any MotionSource = DeviceMotionSource(), freeSpace: @escaping () -> Int64? = DiskSpace.free) {
        self.motion = motion
        self.freeSpace = freeSpace
    }

    func start() {
        refreshStorage()
        motion.start { [weak self] in self?.ingest($0) }
    }

    func stop() { motion.stop() }

    func ingest(_ sample: MotionSample) {
        tilt = LevelCheck.tiltDegrees(gravityX: sample.gravity.x, y: sample.gravity.y, z: sample.gravity.z)
        if firstSample == nil { firstSample = sample.time }
        if sample.rotationSpeed > SteadyCheck.movingRate { lastMoved = sample.time }
        let stillSince = lastMoved ?? firstSample ?? sample.time
        isSteady = sample.time - stillSince >= SteadyCheck.settleSeconds
    }

    func refreshStorage() { freeBytes = freeSpace() }
    func setFrameRate(_ fps: Double?) { self.fps = fps }

    /// In the order they're shown.
    var checks: [RecordingCheck] {
        [StumpsCheck.check(confirmed: stumpsConfirmed),
         LevelCheck.check(tilt: tilt),
         FrameRateCheck.check(fps: fps),
         SteadyCheck.check(isSteady: isSteady),
         StorageCheck.check(freeBytes: freeBytes)]
    }

    /// The fix for the worst check, shown as one line under the chips.
    var topFix: String? {
        checks.filter { $0.level != nil && $0.level != .good && $0.fix != nil }
            .max { ($0.level?.rawValue ?? 0) < ($1.level?.rawValue ?? 0) }?.fix
    }
}
