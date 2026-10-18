// Apple Vision + AVFoundation frame reading for the on-device pose engine.
// Everything else (segmentation, metrics, confidence) is pure Swift in `CREngines`.
// On platforms without Vision this module is empty, so the package still builds anywhere.
#if canImport(Vision) && canImport(AVFoundation)
import AVFoundation
import CoreMedia
import CoreVideo
import Foundation
import ImageIO
import Vision
import CREngines

/// Reads the user's video on the device with `AVAssetReader`, samples it at about `sampleRate`
/// frames a second, and runs `VNDetectHumanBodyPoseRequest` on each sampled frame.
/// Nothing leaves the phone.
///
/// Two modes (docs/plans/2026-10-18-analysis-rescue.md, step A):
/// - `.fullFrame`: body pose on the whole frame (the original path, kept for A/B comparison).
/// - `.strikerCrop`: about twice a second `VNDetectHumanRectanglesRequest` finds everyone,
///   `StrikerTracker` picks and follows the striker, and body pose runs only on a padded crop
///   around them (`regionOfInterest`), so a small, distant batter gets the model's full input
///   resolution. Joints are mapped back to whole-frame coordinates, so nothing downstream changes.
///   Frames where the striker is hidden, too small or not found carry `PoseFrame.gap` and no pose.
public struct VisionPoseSource: PoseSource {
    public enum Mode: Sendable, Equatable {
        case fullFrame
        case strikerCrop(StrikerHint)
    }

    public let mode: Mode
    /// Seconds between person detections in striker-crop mode (pose runs on every sampled frame).
    public var detectionInterval: Double
    public var strikerThresholds: StrikerThresholds
    /// Only read this stretch of the video (seconds). `nil` = all of it. For the Mac harness.
    public var timeRange: ClosedRange<Double>? = nil

    public init(mode: Mode = .fullFrame, detectionInterval: Double = 0.5, strikerThresholds: StrikerThresholds = .standard) {
        self.mode = mode
        self.detectionInterval = detectionInterval
        self.strikerThresholds = strikerThresholds
    }

    public func poses(in url: URL, sampleRate: Double, progress: @escaping @Sendable (Double) -> Void) async throws -> PoseSequence {
        let asset = AVURLAsset(url: url)
        let tracks: [AVAssetTrack]
        do { tracks = try await asset.loadTracks(withMediaType: .video) } catch { throw PoseSourceError.unreadableVideo }
        guard let track = tracks.first else { throw PoseSourceError.noVideoTrack }
        let size: CGSize, transform: CGAffineTransform, nominalFPS: Float, duration: CMTime
        do {
            (size, transform, nominalFPS) = try await track.load(.naturalSize, .preferredTransform, .nominalFrameRate)
            duration = try await asset.load(.duration)
        } catch {
            throw PoseSourceError.unreadableVideo
        }
        let orientation = Self.orientation(of: transform)
        let upright = Self.uprightSize(size, orientation)
        let seconds = max(duration.seconds.isFinite ? duration.seconds : 0, 0)

        let reader: AVAssetReader
        do { reader = try AVAssetReader(asset: asset) } catch { throw PoseSourceError.unreadableVideo }
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange,
        ])
        output.alwaysCopiesSampleData = false
        if let r = timeRange {
            reader.timeRange = CMTimeRange(start: CMTime(seconds: r.lowerBound, preferredTimescale: 600),
                                           end: CMTime(seconds: r.upperBound, preferredTimescale: 600))
        }
        guard reader.canAdd(output) else { throw PoseSourceError.unreadableVideo }
        reader.add(output)
        guard reader.startReading() else { throw PoseSourceError.unreadableVideo }
        defer { reader.cancelReading() }

        var crop: StrikerCropper? = nil
        if case .strikerCrop(let hint) = mode {
            crop = StrikerCropper(tracker: StrikerTracker(hint: hint, frameWidthPixels: upright.width,
                                                          frameHeightPixels: upright.height, thresholds: strikerThresholds),
                                  interval: detectionInterval, width: upright.width, height: upright.height)
        }
        let step = 1 / max(sampleRate, 1)
        var nextTime = timeRange?.lowerBound ?? 0
        var frames: [PoseFrame] = []
        var attempts = 0, failures = 0
        var lastError = ""
        var reported = 0.0

        while let sample = output.copyNextSampleBuffer() {
            try Task.checkCancellation()
            let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            guard time.isFinite, time + 1e-6 >= nextTime, let pixels = CMSampleBufferGetImageBuffer(sample) else { continue }
            nextTime = max(nextTime + step, time + step * 0.5)

            attempts += 1
            do {
                switch mode {
                case .fullFrame:
                    frames.append(PoseFrame(time: time, people: try Self.detect(pixels, orientation)))
                case .strikerCrop:
                    frames.append(try crop!.frame(pixels, orientation, time: time))
                }
            } catch {
                failures += 1
                lastError = error.localizedDescription
                frames.append(PoseFrame(time: time, people: []))
            }
            if seconds > 0, time / seconds - reported >= 0.02 {
                reported = min(1, time / seconds)
                progress(reported)
                await Task.yield()
            }
        }
        if reader.status == .failed { throw PoseSourceError.unreadableVideo }
        // Every frame failing means the detector itself isn't working here: say so, don't
        // pretend the video was empty.
        if attempts > 0, failures == attempts { throw PoseSourceError.detectorFailed(lastError) }
        progress(1)
        return PoseSequence(frames: frames, sampleRate: sampleRate, videoFPS: Double(nominalFPS),
                            width: Int(upright.width.rounded()), height: Int(upright.height.rounded()),
                            durationSeconds: seconds)
    }

    // MARK: Vision

    /// Body pose on the whole frame, or only inside `region` (normalised, top-left origin).
    /// Joints come back in whole-frame coordinates either way.
    static func detect(_ pixels: CVPixelBuffer, _ orientation: CGImagePropertyOrientation,
                       region: NormRect? = nil) throws -> [PosePerson] {
        let request = VNDetectHumanBodyPoseRequest()
        if let region {
            let v = StrikerCrop.visionRect(region)
            request.regionOfInterest = CGRect(x: v.x, y: v.y, width: v.width, height: v.height)
        }
        try VNImageRequestHandler(cvPixelBuffer: pixels, orientation: orientation, options: [:]).perform([request])
        return (request.results ?? []).map { observation in
            var joints: [PoseJoint: PoseKeypoint] = [:]
            let points = (try? observation.recognizedPoints(.all)) ?? [:]
            for (name, joint) in jointNames {
                guard let p = points[name], p.confidence > 0 else { continue }
                // Vision reports points normalised to the region of interest, origin bottom-left;
                // the pose engine's are whole-frame, origin top-left.
                let f = region.map { StrikerCrop.toFrame(regionX: Double(p.location.x), regionY: Double(p.location.y), region: $0) }
                    ?? PoseVector(x: Double(p.location.x), y: 1 - Double(p.location.y))
                joints[joint] = PoseKeypoint(x: f.x, y: f.y, confidence: Double(p.confidence))
            }
            return PosePerson(joints: joints)
        }
    }

    /// Everyone in the frame, whole body (not upper body only), as top-left normalised boxes.
    static func people(_ pixels: CVPixelBuffer, _ orientation: CGImagePropertyOrientation) throws -> [PersonBox] {
        let request = VNDetectHumanRectanglesRequest()
        request.upperBodyOnly = false
        try VNImageRequestHandler(cvPixelBuffer: pixels, orientation: orientation, options: [:]).perform([request])
        return (request.results ?? []).map { o in
            let b = o.boundingBox
            return PersonBox(rect: NormRect(x: Double(b.minX), y: 1 - Double(b.maxY), width: Double(b.width), height: Double(b.height)),
                             confidence: Double(o.confidence))
        }
    }

    static let jointNames: [(VNHumanBodyPoseObservation.JointName, PoseJoint)] = [
        (.nose, .nose), (.leftEye, .leftEye), (.rightEye, .rightEye), (.leftEar, .leftEar), (.rightEar, .rightEar),
        (.neck, .neck), (.leftShoulder, .leftShoulder), (.rightShoulder, .rightShoulder),
        (.leftElbow, .leftElbow), (.rightElbow, .rightElbow), (.leftWrist, .leftWrist), (.rightWrist, .rightWrist),
        (.root, .root), (.leftHip, .leftHip), (.rightHip, .rightHip), (.leftKnee, .leftKnee), (.rightKnee, .rightKnee),
        (.leftAnkle, .leftAnkle), (.rightAnkle, .rightAnkle),
    ]

    // MARK: Striker crop

    /// Striker-crop state for one video: when to look for people again, and the tracker.
    struct StrikerCropper {
        var tracker: StrikerTracker
        let interval: Double
        let width: Double
        let height: Double
        var lastDetection = -Double.infinity
        var gap: StrikerGap? = .notFound

        init(tracker: StrikerTracker, interval: Double, width: Double, height: Double) {
            self.tracker = tracker
            self.interval = interval
            self.width = width
            self.height = height
        }

        /// Everyone the detection pass finds. Far people come from body pose on tiles (Vision's
        /// person-rectangle request misses a 7 %-tall batter on a 4K frame); near people, who can
        /// hide the striker, from the person-rectangle request on the whole frame.
        func detectPeople(_ pixels: CVPixelBuffer, _ orientation: CGImagePropertyOrientation) throws -> [PersonBox] {
            let near = try VisionPoseSource.people(pixels, orientation).filter { $0.rect.height >= 0.15 }
            let tiles: [NormRect]
            if let track = tracker.track {
                // Around the striker, wide enough for the keeper and a step either way.
                var wide = tracker.thresholds
                wide.cropPadding *= 2.5
                tiles = [StrikerCrop.region(around: track, frameWidthPixels: width, frameHeightPixels: height, thresholds: wide)]
            } else {
                tiles = StrikerCrop.searchTiles(hint: tracker.hint, frameWidthPixels: width, frameHeightPixels: height,
                                                thresholds: tracker.thresholds)
            }
            var far: [PersonBox] = []
            for tile in tiles {
                for p in try VisionPoseSource.detect(pixels, orientation, region: tile) {
                    guard let e = Self.extent(p) else { continue }
                    let box = StrikerCrop.personBox(jointExtent: e, frameWidthPixels: width, frameHeightPixels: height)
                    // Overlapping tiles see the same person twice: keep one.
                    if far.contains(where: { ($0.rect.intersection(box)?.area ?? 0) > 0.5 * min($0.rect.area, box.area) }) { continue }
                    far.append(PersonBox(rect: box, confidence: Self.meanConfidence(p)))
                }
            }
            return far + near
        }

        mutating func frame(_ pixels: CVPixelBuffer, _ orientation: CGImagePropertyOrientation, time: Double) throws -> PoseFrame {
            // Look again on schedule, and more often while nobody is being followed.
            let due = tracker.track == nil ? interval / 2 : interval
            if time - lastDetection >= due - 1e-6 {
                lastDetection = time
                gap = tracker.update(try detectPeople(pixels, orientation), time: time).gap
            }
            guard gap == nil, let box = tracker.track else { return PoseFrame(time: time, people: [], gap: gap ?? .notFound) }
            let region = StrikerCrop.region(around: box, frameWidthPixels: width, frameHeightPixels: height,
                                            thresholds: tracker.thresholds)
            let found = try VisionPoseSource.detect(pixels, orientation, region: region)
            // The crop can hold the keeper too: keep the person centred on the striker.
            guard let striker = found.compactMap({ p -> (PosePerson, NormRect, Double)? in
                guard let r = Self.extent(p),
                      !tracker.isNeighbour(StrikerCrop.personBox(jointExtent: r, frameWidthPixels: width, frameHeightPixels: height),
                                           track: box) else { return nil }
                return (p, r, abs(r.midX - box.midX) * width / height + abs(r.midY - box.midY))
            }).min(by: { $0.2 < $1.2 }), striker.2 <= 0.35 * box.height else {
                return PoseFrame(time: time, people: [])
            }
            tracker.refine(with: StrikerCrop.personBox(jointExtent: striker.1, frameWidthPixels: width, frameHeightPixels: height))
            return PoseFrame(time: time, people: [striker.0])
        }

        /// The box around a person's confident joints.
        static func extent(_ p: PosePerson) -> NormRect? {
            let ks = p.joints.values.filter { $0.confidence >= 0.3 }
            guard ks.count >= 4, let x0 = ks.map(\.x).min(), let x1 = ks.map(\.x).max(),
                  let y0 = ks.map(\.y).min(), let y1 = ks.map(\.y).max() else { return nil }
            return NormRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
        }

        static func meanConfidence(_ p: PosePerson) -> Double {
            p.joints.isEmpty ? 0 : p.joints.values.map(\.confidence).reduce(0, +) / Double(p.joints.count)
        }
    }

    // MARK: Orientation

    /// How the stored frames must be turned to appear upright, from the track's transform.
    static func orientation(of t: CGAffineTransform) -> CGImagePropertyOrientation {
        switch (t.a.rounded(), t.b.rounded(), t.c.rounded(), t.d.rounded()) {
        case (0, 1, -1, 0): .right         // portrait, recorded with the home button / USB-C at the bottom
        case (0, -1, 1, 0): .left          // portrait upside down
        case (-1, 0, 0, -1): .down         // landscape, upside down
        default: .up
        }
    }

    static func uprightSize(_ size: CGSize, _ o: CGImagePropertyOrientation) -> CGSize {
        switch o {
        case .left, .right, .leftMirrored, .rightMirrored: CGSize(width: size.height, height: size.width)
        default: size
        }
    }
}
#endif
