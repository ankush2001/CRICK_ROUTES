import Foundation

// Live mode's guards (docs/LIVE_SPEED.md §4, §5): how much to analyse when the phone is warm, and
// when the phone has moved since the taps. Pure, so they are tested with fake readings.

// MARK: - Heat

/// The phone's temperature, as `ProcessInfo.ThermalState` reports it (mapped by the app).
public enum LiveThermalLevel: Int, Sendable, Comparable, CaseIterable, Codable {
    case nominal, fair, serious, critical
    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
}

/// What live mode does at each temperature. Recording always carries on: the camera and the
/// encoder are what heat the phone at 240 fps (the Camera app pays the same); our analysis is
/// the part we can turn down.
public enum LiveThermalPolicy {
    public enum Severity: String, Sendable, Equatable { case good, fair, poor }

    public struct Chip: Sendable, Equatable {
        public var text: String
        public var severity: Severity
        /// One line under the chips, or nil.
        public var detail: String?
    }

    public static func mode(for level: LiveThermalLevel) -> LiveAnalysisMode {
        switch level {
        case .nominal, .fair: .everyBall
        case .serious: .everyOtherBall
        case .critical: .off
        }
    }

    /// Whether the HUD may animate (warm phones get a still card).
    public static func animates(_ level: LiveThermalLevel) -> Bool { level < .serious }

    /// The heat chip, or nil when there is nothing to say.
    public static func chip(for level: LiveThermalLevel) -> Chip? {
        switch level {
        case .nominal: nil
        case .fair: Chip(text: "Warm", severity: .good, detail: nil)
        case .serious: Chip(text: "Phone warm", severity: .fair,
                            detail: "Phone is warm: live results for every other ball. Every ball is still measured after recording.")
        case .critical: Chip(text: "Phone hot", severity: .poor,
                             detail: "Phone is hot: live results paused. Recording continues; everything is measured after recording.")
        }
    }

    /// Said before recording, so nobody is surprised.
    public static let heatNote = "Phones get hot recording 240 fps, more so in the sun. Shade the phone, take it out of its case, and stop between spells."
}

// MARK: - Phone moved

/// One Core Motion reading (device frame: x right, y up, z out of the screen).
public struct MotionReading: Sendable, Equatable {
    public var gravity: (x: Double, y: Double, z: Double)
    /// Gyro rotation rate, rad/s.
    public var rotationRate: (x: Double, y: Double, z: Double)
    /// Seconds, any monotonic clock.
    public var time: Double

    public init(gravity: (x: Double, y: Double, z: Double), rotationRate: (x: Double, y: Double, z: Double), time: Double) {
        self.gravity = gravity
        self.rotationRate = rotationRate
        self.time = time
    }

    public static func == (a: Self, b: Self) -> Bool {
        a.gravity == b.gravity && a.rotationRate == b.rotationRate && a.time == b.time
    }
}

/// Watches the phone against its attitude at the taps. A calibration is only true for one camera
/// position: a tilt of a few tenths of a degree moves the far end by tens of centimetres
/// (docs/SPEED.md §1), so live results pause and the player is asked to recalibrate.
///
/// - **Tilt and roll**: the angle between the smoothed gravity vector and the one at the taps.
/// - **Turn** (about the vertical, invisible to gravity): the gyro's rate about gravity, added up
///   while it is above the sensor's noise, so a knock that settles back cancels out and the
///   gyro's slow drift doesn't count.
/// Each must stay past its threshold for `sustainSeconds` (wind wobble passes).
public struct PhoneMovedDetector: Sendable {
    /// Tilt or roll change that counts as moved, degrees.
    public var tiltThresholdDegrees = 0.3
    /// Turn that counts as moved, degrees.
    public var turnThresholdDegrees = 0.5
    /// How long a change must last, seconds.
    public var sustainSeconds = 0.5
    /// Gravity smoothing time constant, seconds.
    public var smoothingSeconds = 0.25
    /// Rotation slower than this (rad/s) is the gyro's noise and drift, not a move.
    public var gyroNoise = 0.02

    private var reference: (Double, Double, Double)?
    private var smoothed: (Double, Double, Double)?
    private var lastTime: Double?
    private var turnRadians = 0.0
    private var pastSince: Double?
    public private(set) var hasMoved = false

    public init() {}

    /// Starts watching from this attitude (at the taps, and after each recalibration).
    public mutating func reset(reference g: (x: Double, y: Double, z: Double)) {
        reference = Self.unit((g.x, g.y, g.z))
        smoothed = reference
        lastTime = nil
        turnRadians = 0
        pastSince = nil
        hasMoved = false
    }

    public var isWatching: Bool { reference != nil }

    /// Degrees between the smoothed gravity and the reference.
    public var tiltChangeDegrees: Double {
        guard let r = reference, let s = smoothed else { return 0 }
        let d = max(-1, min(1, r.0 * s.0 + r.1 * s.1 + r.2 * s.2))
        return acos(d) * 180 / .pi
    }

    public var turnDegrees: Double { abs(turnRadians) * 180 / .pi }

    /// Adds a reading; returns true once the phone has moved (and stays true until `reset`).
    @discardableResult
    public mutating func add(_ m: MotionReading) -> Bool {
        guard let _ = reference else { return false }
        let g = Self.unit((m.gravity.x, m.gravity.y, m.gravity.z))
        let dt = lastTime.map { max(0, min(0.5, m.time - $0)) } ?? 0
        lastTime = m.time
        if let s = smoothed, dt > 0 {
            let a = dt / (smoothingSeconds + dt)
            smoothed = Self.unit((s.0 + a * (g.0 - s.0), s.1 + a * (g.1 - s.1), s.2 + a * (g.2 - s.2)))
        } else if smoothed == nil {
            smoothed = g
        }
        // Rotation about the vertical: the gyro's rate along gravity (device frame).
        let rate = m.rotationRate.x * g.0 + m.rotationRate.y * g.1 + m.rotationRate.z * g.2
        if abs(rate) > gyroNoise { turnRadians += rate * dt }
        guard !hasMoved else { return true }
        let past = tiltChangeDegrees > tiltThresholdDegrees || turnDegrees > turnThresholdDegrees
        if past {
            if pastSince == nil { pastSince = m.time }
            if m.time - (pastSince ?? m.time) >= sustainSeconds { hasMoved = true }
        } else {
            pastSince = nil
        }
        return hasMoved
    }

    static func unit(_ v: (Double, Double, Double)) -> (Double, Double, Double) {
        let n = (v.0 * v.0 + v.1 * v.1 + v.2 * v.2).squareRoot()
        return n > 0 ? (v.0 / n, v.1 / n, v.2 / n) : (0, -1, 0)
    }
}
