import Foundation
import CRContract

/// A point in normalised image coordinates: (0, 0) top-left, (1, 1) bottom-right of the upright
/// frame, as the calibration taps are stored (`Calibration.imagePoints`).
public struct ImagePoint: Codable, Sendable, Equatable, Hashable {
    public var x: Double
    public var y: Double
    public init(x: Double, y: Double) { self.x = x; self.y = y }
}

/// A camera lens model for one camera **and** mode (resolution, aspect ratio, field of view),
/// in the OpenCV Brown–Conrady form: camera matrix (fx, fy, cx, cy in pixels of the reference
/// frame) and distortion (k1, k2, k3 radial; p1, p2 tangential).
///
/// Lens correction is applied **to points, not frames** (docs/CAMERA_LINK.md §9): tapped pitch
/// points, ball centres and pose joints go through `undistort` before any geometry, and
/// detection keeps running on the raw frames.
public struct LensProfile: Codable, Sendable, Equatable, Identifiable {
    public enum Status: String, Codable, Sendable {
        /// No distortion: a phone lens or a camera's own corrected view.
        case identity
        /// Fitted from checkerboard clips and checked on the validation day.
        case validated
        /// A slot without measured numbers, or numbers not yet checked: never used for lengths.
        case unvalidated
    }

    public var id: String
    public var name: String
    public var lensMode: LensMode
    public var status: Status
    /// Size of the frame the numbers were fitted on, in pixels (points scale from any size).
    public var referenceWidth: Double
    public var referenceHeight: Double
    public var fx: Double, fy: Double, cx: Double, cy: Double
    public var k1: Double, k2: Double, k3: Double, p1: Double, p2: Double
    /// Where the numbers came from, in plain words.
    public var note: String

    public init(id: String, name: String, lensMode: LensMode, status: Status, referenceWidth: Double, referenceHeight: Double,
                fx: Double, fy: Double, cx: Double, cy: Double,
                k1: Double = 0, k2: Double = 0, k3: Double = 0, p1: Double = 0, p2: Double = 0, note: String) {
        self.id = id
        self.name = name
        self.lensMode = lensMode
        self.status = status
        self.referenceWidth = referenceWidth
        self.referenceHeight = referenceHeight
        self.fx = fx; self.fy = fy; self.cx = cx; self.cy = cy
        self.k1 = k1; self.k2 = k2; self.k3 = k3; self.p1 = p1; self.p2 = p2
        self.note = note
    }

    /// Whether lengths may be measured through this profile.
    public var isUsableForMeasurement: Bool { status != .unvalidated }

    public var hasDistortion: Bool { [k1, k2, k3, p1, p2].contains { $0 != 0 } }

    // MARK: Point mapping

    /// Where an ideal (pinhole) point appears in the distorted picture. The forward model.
    public func distort(_ p: ImagePoint) -> ImagePoint {
        let (x, y) = toCamera(p)
        let (xd, yd) = distortCamera(x, y)
        return fromCamera(xd, yd)
    }

    /// Where a point seen in the distorted picture would be through a pinhole camera: the
    /// inverse model, solved by fixed-point iteration (as OpenCV's `undistortPoints`). Accurate to
    /// well under a hundredth of a pixel inside the frame for realistic coefficients.
    public func undistort(_ p: ImagePoint, iterations: Int = 20) -> ImagePoint {
        guard hasDistortion else { return p }
        let (xd, yd) = toCamera(p)
        var x = xd, y = yd
        for _ in 0..<iterations {
            let r2 = x * x + y * y
            let radial = 1 + k1 * r2 + k2 * r2 * r2 + k3 * r2 * r2 * r2
            guard radial > 1e-6 else { break }   // outside the model's valid range: stop, don't diverge
            let dx = 2 * p1 * x * y + p2 * (r2 + 2 * x * x)
            let dy = p1 * (r2 + 2 * y * y) + 2 * p2 * x * y
            x = (xd - dx) / radial
            y = (yd - dy) / radial
        }
        return fromCamera(x, y)
    }

    public func undistort(_ points: [ImagePoint]) -> [ImagePoint] { points.map { undistort($0) } }

    func distortCamera(_ x: Double, _ y: Double) -> (Double, Double) {
        let r2 = x * x + y * y
        let radial = 1 + k1 * r2 + k2 * r2 * r2 + k3 * r2 * r2 * r2
        return (x * radial + 2 * p1 * x * y + p2 * (r2 + 2 * x * x),
                y * radial + p1 * (r2 + 2 * y * y) + 2 * p2 * x * y)
    }

    private func toCamera(_ p: ImagePoint) -> (Double, Double) {
        ((p.x * referenceWidth - cx) / fx, (p.y * referenceHeight - cy) / fy)
    }

    private func fromCamera(_ x: Double, _ y: Double) -> ImagePoint {
        ImagePoint(x: (fx * x + cx) / referenceWidth, y: (fy * y + cy) / referenceHeight)
    }
}

extension LensProfile {
    /// No correction: a phone, or a camera's own corrected view (Osmo "Standard (Dewarp)", GoPro "Linear").
    public static let identity = LensProfile(
        id: "identity", name: "No correction", lensMode: .standard, status: .identity,
        referenceWidth: 1920, referenceHeight: 1080, fx: 1920, fy: 1920, cx: 960, cy: 540,
        note: "Pinhole camera: the picture is used as recorded.")

    /// **Placeholder, unvalidated.** The slot for the Osmo Nano's Wide view at 1080p 16:9. It has
    /// no measured numbers yet (zero distortion), so it changes nothing and is never used for
    /// lengths. The real numbers come from founder test T9 (docs/CAMERA_LINK.md §9a).
    public static let osmoNanoWidePlaceholder = LensProfile(
        id: "dji.osmo-nano.1080p-16x9.wide", name: "Osmo Nano · Wide · 1080p (placeholder)", lensMode: .wide,
        status: .unvalidated, referenceWidth: 1920, referenceHeight: 1080, fx: 1920, fy: 1920, cx: 960, cy: 540,
        note: "Unvalidated placeholder with no measured numbers. Fit it from the T9 checkerboard clip (docs/CAMERA_LINK.md §9a) before using it.")

    /// The profile to use for a clip: identity unless the clip is in a wide view and we have a
    /// profile slot for that camera (phase 1: only the unvalidated Nano placeholder).
    public static func profile(for camera: CameraModel, lens: LensMode) -> LensProfile {
        switch (camera, lens) {
        case (.osmoNano, .wide): .osmoNanoWidePlaceholder
        default: .identity
        }
    }
}

/// Guesses the lens mode of a clip from what the file says. Nothing here is verified on a Nano
/// file yet (T5): DJI's mode may not be written in the file at all.
public enum LensModeClassifier {
    public static func classify(_ facts: ClipFacts, camera: CameraModel) -> LensMode {
        // Phones: the main lens fits the pinhole model well enough (today's behaviour).
        guard camera.isActionCamera else { return camera == .iPhone ? .standard : .unknown }
        let text = facts.metadataText
        let wideWords = ["fisheye", "superview", "hyperview", "ultra wide", "ultrawide", "fov: wide", "fov=wide", "wide fov"]
        let standardWords = ["dewarp", "linear", "standard fov", "fov: standard", "fov=standard"]
        if wideWords.contains(where: text.contains) { return .wide }
        if standardWords.contains(where: text.contains) { return .standard }
        // DJI writes gyro data only with EIS off and the FOV set to Wide (Osmo Nano manual p.15).
        if camera.isDJI && facts.hasTimedMetadataTrack { return .wide }
        return .unknown
    }

    /// What to tell the person about the lens, or nil when there's nothing to say.
    public static func note(for lens: LensMode, camera: CameraModel) -> String? {
        guard camera.isActionCamera else { return nil }
        switch lens {
        case .standard:
            return nil
        case .wide:
            return "This looks like the Wide view, which bends the pitch near the edges. The pitch calibration may be less accurate, and length won't be shown until we have a checked lens profile. Film in Standard (Dewarp) next time."
        case .unknown:
            return "We can't tell which field of view this was filmed in. If it was Wide, the pitch calibration may be less accurate. Standard (Dewarp) works best."
        }
    }
}
