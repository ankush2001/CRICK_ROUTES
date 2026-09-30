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
public struct VisionPoseSource: PoseSource {
    public init() {}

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
        guard reader.canAdd(output) else { throw PoseSourceError.unreadableVideo }
        reader.add(output)
        guard reader.startReading() else { throw PoseSourceError.unreadableVideo }
        defer { reader.cancelReading() }

        let step = 1 / max(sampleRate, 1)
        var nextTime = 0.0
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
                frames.append(PoseFrame(time: time, people: try Self.detect(pixels, orientation)))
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

    static func detect(_ pixels: CVPixelBuffer, _ orientation: CGImagePropertyOrientation) throws -> [PosePerson] {
        let request = VNDetectHumanBodyPoseRequest()
        try VNImageRequestHandler(cvPixelBuffer: pixels, orientation: orientation, options: [:]).perform([request])
        return (request.results ?? []).map { observation in
            var joints: [PoseJoint: PoseKeypoint] = [:]
            let points = (try? observation.recognizedPoints(.all)) ?? [:]
            for (name, joint) in jointNames {
                guard let p = points[name], p.confidence > 0 else { continue }
                // Vision's origin is bottom-left; the pose engine's is top-left.
                joints[joint] = PoseKeypoint(x: Double(p.location.x), y: 1 - Double(p.location.y), confidence: Double(p.confidence))
            }
            return PosePerson(joints: joints)
        }
    }

    static let jointNames: [(VNHumanBodyPoseObservation.JointName, PoseJoint)] = [
        (.nose, .nose), (.leftEye, .leftEye), (.rightEye, .rightEye), (.leftEar, .leftEar), (.rightEar, .rightEar),
        (.neck, .neck), (.leftShoulder, .leftShoulder), (.rightShoulder, .rightShoulder),
        (.leftElbow, .leftElbow), (.rightElbow, .rightElbow), (.leftWrist, .leftWrist), (.rightWrist, .rightWrist),
        (.root, .root), (.leftHip, .leftHip), (.rightHip, .rightHip), (.leftKnee, .leftKnee), (.rightKnee, .rightKnee),
        (.leftAnkle, .leftAnkle), (.rightAnkle, .rightAnkle),
    ]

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
