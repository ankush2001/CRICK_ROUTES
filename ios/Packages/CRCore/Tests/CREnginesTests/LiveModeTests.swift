import Foundation
import Testing
@testable import CRContract
@testable import CRDomain
@testable import CREngines

// Live mode (docs/LIVE_SPEED.md): buffers, camera frames, the live detector against the offline
// pass on rendered deliveries, the pipeline's bounds, the heat policy and the phone-moved guard.

// MARK: - Streaming a rendered video as the camera would

/// Frames of a rendered video in camera order: a scan frame every `scanEvery` frames and, while
/// the detector wants them, frames of its flight region (in batches, as the pipeline hands them over).
struct LiveStream {
    var src: SyntheticBallSource
    var thresholds = smallThresholds
    var batch = 1

    func scanFrames() async throws -> [ScanFrame] {
        var out: [ScanFrame] = []
        try await src.scanFrames(in: URL(fileURLWithPath: "/dev/null"), every: thresholds.scanEvery, width: thresholds.scanWidth,
                                 progress: { _ in }) { out.append($0) }
        return out
    }

    func frame(_ i: Int, region: PixelRect) async throws -> BallFrame {
        var f: BallFrame?
        // Half a frame either side of frame i, so rounding can't miss it.
        try await src.frames(in: URL(fileURLWithPath: "/dev/null"), start: (Double(i) - 0.5) / src.fps, duration: 1 / src.fps, region: region) {
            f = $0; return false
        }
        return try #require(f, "frame \(i)")
    }

    /// Runs the whole video through `detector`. `at` is called before each frame (to move the phone, change the heat…).
    func run(_ detector: inout LiveDeliveryDetector, at: ((Double, inout LiveDeliveryDetector) -> [LiveDeliveryDetector.Event])? = nil)
        async throws -> [LiveDeliveryDetector.Event] {
        let scans = try await scanFrames()
        var events: [LiveDeliveryDetector.Event] = []
        var pending: [BallFrame] = []
        var i = 0
        while Double(i) / src.fps < src.duration {
            let t = Double(i) / src.fps
            if let at { events += at(t, &detector) }
            if i % thresholds.scanEvery == 0, i / thresholds.scanEvery < scans.count {
                events += detector.addFrames(pending)
                pending = []
                events += detector.addScan(scans[i / thresholds.scanEvery])
            }
            if detector.wantsFrames, let region = detector.region {
                pending.append(try await frame(i, region: region))
                if pending.count >= batch { events += detector.addFrames(pending); pending = [] }
            }
            i += 1
        }
        events += detector.addFrames(pending)
        return events
    }
}

func balls(_ events: [LiveDeliveryDetector.Event]) -> [LiveBallResult] {
    events.compactMap { if case .ball(let r) = $0 { r } else { nil } }
}

func liveCalibration(segment: Int = 0, pitch: SyntheticPitch = smallPitch) throws -> LiveCalibration {
    LiveCalibration(try PitchCalibration.fit(pitch.taps(noise: 0.3), width: pitch.width, height: pitch.height), segment: segment)
}

func liveDetector(fps: Double = 120, ballType: BallType? = nil) throws -> LiveDeliveryDetector {
    var d = LiveDeliveryDetector(settings: .init(fps: fps, ballType: ballType, bowlerType: .pace, zones: try contractZones()),
                                 thresholds: smallThresholds)
    d.setCalibration(try liveCalibration())
    return d
}

@Suite("Live mode: per-ball detector on rendered deliveries")
struct LiveDetectorTests {
    static var flight: SyntheticFlight { var f = SyntheticFlight(); f.lengthFromBatter = 7.5; return f }

    @Test func liveFindsTheBallTheOfflinePassFinds() async throws {
        let src = SyntheticBallSource(pitch: smallPitch, flights: [Self.flight], duration: 4.6)
        // Offline: the post-recording pass on the same video, with the same taps.
        let context = ballContext(calibration: smallPitch.contractCalibration(noise: 0.3), duration: 4.6)
        let offline = try await BallAnalysis.run(url: URL(fileURLWithPath: "/dev/null"), context: context, source: src,
                                                 zones: try contractZones(), thresholds: smallThresholds)
        let o = try #require(offline.deliveries.first)

        var detector = try liveDetector()
        let events = try await LiveStream(src: src).run(&detector)
        let live = balls(events)
        #expect(live.count == 1)
        let l = try #require(live.first)
        let armed = try #require(events.compactMap { if case .armed(let t) = $0 { t } else { nil } }.first)
        #expect(armed < l.release, "armed by the bowler's strides before the ball left the hand")
        #expect(l.number == 1)
        #expect(abs(l.release - o.ball.release) < 1e-9, "same first tracked frame")
        #expect(l.bounce == o.ball.bounce?.time)
        let os = try #require(o.speed), ls = try #require(l.speedKph)
        #expect(abs(ls - os.kph) < 0.05 && l.speedLowKph == os.lowKph && l.speedHighKph == os.highKph)
        #expect(l.lengthM == o.length?.metres && l.lengthZone == o.length?.zone)
        #expect((l.speedConfidence ?? 1) <= BallThresholds.unvalidatedSpeedCap)
        // Published from the frames just after the bounce, not seconds later.
        let after = try #require(l.analysedUpTo.flatMap { a in l.bounce.map { a - $0 } })
        #expect(after >= 0 && after < 0.5, "waited \(after) s of video after the bounce")
    }

    @Test func batchesOnSeveralCoresGiveTheSameAnswer() async throws {
        let src = SyntheticBallSource(pitch: smallPitch, flights: [Self.flight], duration: 4.6)
        var one = try liveDetector(), many = try liveDetector()
        let a = balls(try await LiveStream(src: src, batch: 1).run(&one))
        let b = balls(try await LiveStream(src: src, batch: 13).run(&many))
        #expect(a.count == 1 && b.count == 1)
        #expect(a.first?.speedKph == b.first?.speedKph && a.first?.bounce == b.first?.bounce && a.first?.lengthM == b.first?.lengthM)
    }

    @Test func withoutACalibrationNothingIsAnalysedLive() async throws {
        let src = SyntheticBallSource(pitch: smallPitch, flights: [Self.flight], duration: 4.6)
        var d = try liveDetector()
        d.setCalibration(nil)
        let events = try await LiveStream(src: src).run(&d)
        #expect(events.isEmpty)
        #expect(!d.wantsFrames && d.region == nil)
    }

    @Test func thePhoneMovingMidDeliveryDropsItsWindow() async throws {
        let src = SyntheticBallSource(pitch: smallPitch, flights: [Self.flight], duration: 4.6)
        var d = try liveDetector()
        let events = try await LiveStream(src: src).run(&d) { t, det in
            if abs(t - Self.flight.releaseTime) < 0.5 / 120 { det.setCalibration(nil) }   // moved at release
            return []
        }
        #expect(balls(events).isEmpty)
    }

    @Test func hotPhonesStopAndWarmPhonesDoEveryOtherBall() async throws {
        var f2 = Self.flight
        f2.releaseTime = 8.0
        let src = SyntheticBallSource(pitch: smallPitch, flights: [Self.flight, f2], duration: 10.5)
        var every = try liveDetector()
        #expect(balls(try await LiveStream(src: src).run(&every)).count == 2)

        var warm = try liveDetector()
        warm.setMode(.everyOtherBall)
        let w = balls(try await LiveStream(src: src).run(&warm))
        #expect(w.count == 1 && abs((w.first?.release ?? 0) - Self.flight.releaseTime) < 0.1)

        var hot = try liveDetector()
        hot.setMode(.off)
        #expect(try await LiveStream(src: src).run(&hot).isEmpty)
    }

    @Test func aDroppedWindowSaysItWillBeMeasuredAfterRecording() async throws {
        let src = SyntheticBallSource(pitch: smallPitch, flights: [Self.flight], duration: 4.6)
        var d = try liveDetector()
        var dropped = false
        let events = try await LiveStream(src: src).run(&d) { t, det in
            guard !dropped, det.isArmed, t > Self.flight.releaseTime - 0.2 else { return [] }
            dropped = true
            return det.dropWindow(at: t)
        }
        #expect(events.contains { if case .skipped(let s) = $0 { s.reason == .fellBehind } else { false } })
        #expect(balls(events).isEmpty)
        let shown = events.compactMap { if case .skipped(let s) = $0 { LiveBallText.skipped(s) } else { nil } }
        #expect(shown.first?.contains("measured after recording") == true)
    }

    @Test func aTriggerWithNoBallClosesQuietly() async throws {
        // The bowler's strides, but no ball to see (the ball is the colour of the pitch).
        let src = SyntheticBallSource(pitch: smallPitch, flights: [Self.flight], duration: 6.0, ballValue: 100)
        var d = try liveDetector()
        let events = try await LiveStream(src: src).run(&d)
        #expect(events.contains { if case .armed = $0 { true } else { false } })
        #expect(events.contains { if case .closed = $0 { true } else { false } })
        #expect(balls(events).isEmpty)
    }
}

// MARK: - Pipeline (threads, bounds)

@Suite("Live mode: pipeline")
struct LivePipelineTests {
    final class Sink: @unchecked Sendable {
        private let lock = NSLock()
        private var items: [LiveDeliveryDetector.Event] = []
        func add(_ e: LiveDeliveryDetector.Event) { lock.withLock { items.append(e) } }
        var all: [LiveDeliveryDetector.Event] { lock.withLock { items } }
    }

    func pipeline(_ sink: Sink, limits: LiveBallPipeline.Limits = .init()) throws -> LiveBallPipeline {
        let p = LiveBallPipeline(settings: .init(fps: 120, bowlerType: .pace, zones: try contractZones()), thresholds: smallThresholds,
                                 limits: limits, clock: { 42 }, handler: { sink.add($0) })
        p.setCalibration(try liveCalibration())
        return p
    }

    @Test func thePipelineGivesTheDetectorsAnswerAndStampsTheTime() async throws {
        let src = SyntheticBallSource(pitch: smallPitch, flights: [LiveDetectorTests.flight], duration: 4.6)
        let stream = LiveStream(src: src)
        let sink = Sink()
        let p = try pipeline(sink)
        let scans = try await stream.scanFrames()
        var i = 0
        while Double(i) / src.fps < src.duration {
            if i % smallThresholds.scanEvery == 0, i / smallThresholds.scanEvery < scans.count {
                p.submit(scan: scans[i / smallThresholds.scanEvery])
                p.waitUntilIdle()   // so `wantsCrops` is current for the next frame
            }
            if p.wantsCrops, let region = p.region { p.submit(frame: try await stream.frame(i, region: region)) }
            i += 1
        }
        p.waitUntilIdle()
        var reference = try liveDetector()
        let expected = balls(try await stream.run(&reference))
        let got = balls(sink.all)
        #expect(got.count == 1)
        #expect(got.first?.speedKph == expected.first?.speedKph && got.first?.lengthM == expected.first?.lengthM)
        #expect(got.first?.publishedAt == 42, "stamped with the recording clock")
        #expect(p.stats.windowsDropped == 0 && p.stats.framesAnalysed > 0)
    }

    @Test func fallingBehindDropsTheDeliveryInsteadOfGrowing() async throws {
        let src = SyntheticBallSource(pitch: smallPitch, flights: [LiveDetectorTests.flight], duration: 4.6)
        let stream = LiveStream(src: src)
        let sink = Sink()
        let p = try pipeline(sink, limits: .init(maxPendingFrames: 3, batchFrames: 2))
        let scans = try await stream.scanFrames()
        // Arm it with the bowler's strides.
        for s in scans where s.time < LiveDetectorTests.flight.releaseTime - 0.3 { p.submit(scan: s) }
        p.waitUntilIdle()
        #expect(p.wantsCrops)
        let region = try #require(p.region)
        // Then a burst of frames faster than it can analyse them.
        let burst = try await (0..<60).asyncMap { try await stream.frame(Int((LiveDetectorTests.flight.releaseTime - 0.25) * 120) + $0, region: region) }
        for f in burst { p.submit(frame: f) }
        p.waitUntilIdle()
        #expect(p.stats.windowsDropped >= 1)
        #expect(p.stats.maxPendingFrames <= 3, "never more than the limit waiting")
        #expect(sink.all.contains { if case .skipped(let s) = $0 { s.reason == .fellBehind } else { false } })
        #expect(balls(sink.all).isEmpty)
    }
}

extension Sequence {
    func asyncMap<T>(_ transform: (Element) async throws -> T) async rethrows -> [T] {
        var out: [T] = []
        for e in self { out.append(try await transform(e)) }
        return out
    }
}

// MARK: - Buffers and camera frames

@Suite("Live mode: buffers and camera frames")
struct LiveFrameTests {
    @Test func theRingKeepsTheNewestAndCountsWhatItDrops() {
        var r = BoundedRing<Int>(capacity: 3)
        #expect(r.isEmpty && r.last == nil)
        for i in 1...5 { r.append(i) }
        #expect(r.elements == [3, 4, 5] && r.count == 3 && r.dropped == 2 && r.last == 5 && r[0] == 3)
        r.removeAll()
        #expect(r.isEmpty)
        r.append(9)
        #expect(r.elements == [9])
    }

    @Test func theQueueRefusesPastItsLimit() {
        var q = BoundedQueue<Int>(capacity: 2)
        let one = q.push(1), two = q.push(2), three = q.push(3)
        #expect(one && two && !three && q.refused == 1 && q.isFull)
        let first = q.pop(max: 1)
        #expect(first == [1])
        let four = q.push(4)
        #expect(four)
        q.removeAll { $0 == 2 }
        let rest = q.pop()
        #expect(rest == [4] && q.isEmpty)
    }

    @Test func orientationsMapUprightPixelsToStoredOnes() {
        // A 4 × 2 stored buffer; portrait (`.right`) makes it 2 × 4 upright.
        #expect(UprightOrientation.right.uprightSize(storedWidth: 4, storedHeight: 2) == (2, 4))
        #expect(UprightOrientation.right.stored(0, 0, w: 4, h: 2) == (0, 1))   // top-left upright = bottom-left stored
        #expect(UprightOrientation.left.stored(0, 0, w: 4, h: 2) == (3, 0))
        #expect(UprightOrientation.down.stored(0, 0, w: 4, h: 2) == (3, 1))
        #expect(UprightOrientation(rotationDegrees: 89.6) == .right && UprightOrientation(rotationDegrees: -90) == .left
                && UprightOrientation(rotationDegrees: 180) == .down && UprightOrientation(rotationDegrees: 360) == .up)
        // Every upright pixel of a rectangle lands inside its stored rectangle.
        for o in UprightOrientation.allCases {
            let (uw, uh) = o.uprightSize(storedWidth: 64, storedHeight: 36)
            let r = PixelRect(x0: 3, y0: 5, x1: min(uw, 21), y1: min(uh, 30))
            let s = o.storedRect(of: r, storedWidth: 64, storedHeight: 36)
            #expect(s.x0 % 2 == 0 && s.y0 % 2 == 0)
            for y in r.y0..<r.y1 { for x in r.x0..<r.x1 {
                let (xs, ys) = o.stored(x, y, w: 64, h: 36)
                #expect(xs >= s.x0 && xs < s.x1 && ys >= s.y0 && ys < s.y1)
            } }
        }
    }

    @Test func gravityPicksTheOrientationAndTurnsIntoCameraAxes() {
        #expect(UprightOrientation(gravityX: 0.05, y: -0.99) == .right)   // standing up
        #expect(UprightOrientation(gravityX: -0.99, y: 0.1) == .up)       // on its side, top to the left
        #expect(UprightOrientation(gravityX: 0.99, y: 0.1) == .down)
        #expect(UprightOrientation(gravityX: 0, y: 0.99) == .left)
        // Upright and level, looking at the horizon: gravity is straight down the picture.
        for (o, g) in [(UprightOrientation.right, (0.0, -1.0, 0.0)), (.up, (-1.0, 0.0, 0.0)), (.down, (1.0, 0.0, 0.0)), (.left, (0.0, 1.0, 0.0))] {
            let c = o.cameraGravity(deviceX: g.0, y: g.1, z: g.2)
            #expect(abs(c[0]) < 1e-12 && abs(c[1] - 1) < 1e-12 && abs(c[2]) < 1e-12, "\(o): \(c)")
        }
        // Tilted to look down: gravity gains a forward part.
        let down = 6.0 * .pi / 180
        let c = UprightOrientation.right.cameraGravity(deviceX: 0, y: -cos(down), z: -sin(down))
        #expect(abs(c[2] - sin(down)) < 1e-12 && c[1] > 0.99)
    }

    /// 4:2:0 planes of a grey picture with a white disc and one red block.
    func planes(w: Int, h: Int) -> (y: [UInt8], c: [UInt8]) {
        var y = [UInt8](repeating: 100, count: w * h), c = [UInt8](repeating: 128, count: w * h / 2)
        for yy in 0..<h { for x in 0..<w where (x - 20) * (x - 20) + (yy - 12) * (yy - 12) <= 16 { y[yy * w + x] = 240 } }
        // Red: high Cr, low Cb over a 4 × 4 block at (40, 8).
        for yy in 8..<12 { for x in 40..<44 { y[yy * w + x] = 81 } }
        for cy in 4..<6 { for cx in 20..<22 { c[cy * w + cx * 2] = 90; c[cy * w + cx * 2 + 1] = 240 } }
        return (y, c)
    }

    @Test func cameraCopiesBecomeTheFramesTheDetectorReads() {
        let w = 64, h = 32
        let (y, c) = planes(w: w, h: h)
        let crop = y.withUnsafeBufferPointer { yb in c.withUnsafeBufferPointer { cb in
            LiveYUVCrop(time: 1.5, orientation: .up, storedWidth: w, storedHeight: h, region: PixelRect(x0: 2, y0: 3, x1: 60, y1: 30),
                        luma: yb.baseAddress!, lumaBytesPerRow: w, chroma: cb.baseAddress!, chromaBytesPerRow: w)
        } }
        let f = crop.ballFrame()
        #expect(f.time == 1.5 && f.region == PixelRect(x0: 2, y0: 3, x1: 60, y1: 30))
        func at(_ x: Int, _ yy: Int) -> (UInt8, UInt8) { let i = (yy - 3) * 58 + (x - 2); return (f.value[i], f.spread[i]) }
        #expect(at(5, 5) == (100, 0), "grey: value is the brightness, no spread")
        #expect(at(20, 12) == (240, 0), "the white ball")
        let red = at(41, 9)
        #expect(red.0 > 230 && red.1 > 150, "a red patch is bright but not white: \(red)")
        #expect(crop.byteCount == crop.luma.count + crop.chroma.count)
    }

    @Test func portraitCopiesAreTurnedUpright() {
        // Stored landscape 64 × 32; portrait upright is 32 × 64. The white disc at stored (20, 12)
        // is upright at (x = h − 1 − 12, y = 20) = (19, 20).
        let w = 64, h = 32
        let (y, c) = planes(w: w, h: h)
        let crop = y.withUnsafeBufferPointer { yb in c.withUnsafeBufferPointer { cb in
            LiveYUVCrop(time: 0, orientation: .right, storedWidth: w, storedHeight: h, region: PixelRect(x0: 0, y0: 0, x1: 32, y1: 64),
                        luma: yb.baseAddress!, lumaBytesPerRow: w, chroma: cb.baseAddress!, chromaBytesPerRow: w)
        } }
        let f = crop.ballFrame()
        #expect(f.region.width == 32 && f.region.height == 64)
        #expect(f.value[20 * 32 + 19] == 240)
        #expect(f.value[0] == 100)
        // The scan frame: the same picture, upright, averaged down.
        let s = y.withUnsafeBufferPointer { ScanFrame.fromLuma(time: 0, orientation: .right, storedWidth: w, storedHeight: h,
                                                               luma: $0.baseAddress!, bytesPerRow: w, width: 16) }
        #expect(s.width == 16 && s.height == 32)
        #expect(s.luma[10 * 16 + 9] > 150, "the disc, averaged: \(s.luma[10 * 16 + 9])")
        #expect(s.luma[0] == 100)
    }
}

// MARK: - Heat and phone moved

@Suite("Live mode: heat policy and phone-moved guard")
struct LivePolicyTests {
    @Test func heatTurnsLiveAnalysisDownNeverTheRecording() {
        #expect(LiveThermalPolicy.mode(for: .nominal) == .everyBall && LiveThermalPolicy.mode(for: .fair) == .everyBall)
        #expect(LiveThermalPolicy.mode(for: .serious) == .everyOtherBall)
        #expect(LiveThermalPolicy.mode(for: .critical) == .off)
        #expect(LiveThermalPolicy.chip(for: .nominal) == nil)
        #expect(LiveThermalPolicy.chip(for: .serious)?.severity == .fair)
        #expect(LiveThermalPolicy.chip(for: .serious)?.detail?.contains("every other ball") == true)
        #expect(LiveThermalPolicy.chip(for: .critical)?.detail?.contains("Recording continues") == true)
        #expect(LiveThermalPolicy.animates(.fair) && !LiveThermalPolicy.animates(.serious))
        #expect(LiveThermalPolicy.heatNote.contains("240 fps"))
    }

    /// A fake Core Motion stream at 50 Hz.
    struct FakeMotion {
        var time = 0.0
        var gravity = (x: 0.0, y: -cos(0.1), z: -sin(0.1))
        mutating func read(_ seconds: Double, rate: (Double, Double, Double) = (0, 0, 0), tilt: Double = 0,
                           into d: inout PhoneMovedDetector) -> Bool {
            var moved = false
            for _ in 0..<Int(seconds * 50) {
                time += 0.02
                let a = 0.1 + tilt * .pi / 180
                gravity = (0, -cos(a), -sin(a))
                moved = d.add(MotionReading(gravity: gravity, rotationRate: rate, time: time))
            }
            return moved
        }
    }

    func watching() -> (PhoneMovedDetector, FakeMotion) {
        var d = PhoneMovedDetector()
        let m = FakeMotion()
        d.reset(reference: m.gravity)
        return (d, m)
    }

    @Test func aStillPhoneOnATripodHasNotMoved() {
        var (d, m) = watching()
        let moved = m.read(30, rate: (0.004, -0.003, 0.005), tilt: 0.05, into: &d)
        #expect(!moved, "sensor noise and gyro drift")
        #expect(d.turnDegrees == 0 && d.tiltChangeDegrees < 0.1)
    }

    @Test func aTiltThatStaysIsAMove() {
        var (d, m) = watching()
        let still = m.read(1, into: &d)
        let brief = m.read(0.3, tilt: 0.8, into: &d)
        let stays = m.read(0.6, tilt: 0.8, into: &d)
        let back = m.read(1, tilt: 0, into: &d)
        #expect(!still)
        #expect(!brief, "not yet: it must last half a second")
        #expect(stays)
        #expect(back, "stays moved until recalibrated")
        d.reset(reference: m.gravity)
        let after = m.read(1, into: &d)
        #expect(!after)
    }

    @Test func aKnockThatSettlesBackIsNotAMove() {
        var (d, m) = watching()
        // A sharp knock (pitching the phone 1.5° for a tenth of a second), then back where it was.
        let knock = m.read(0.1, rate: (0.4, 0, 0), tilt: 1.5, into: &d)
        let settled = m.read(2, tilt: 0, into: &d)
        #expect(!knock && !settled)
    }

    @Test func turningOnTheTripodIsCaughtByTheGyro() {
        var (d, m) = watching()
        // 0.3 rad/s about the vertical for 0.1 s ≈ 1.4°, then still: gravity can't see it.
        let g = m.gravity
        let turning = m.read(0.1, rate: (g.x * 0.3, g.y * 0.3, g.z * 0.3), into: &d)
        let turned = m.read(1, into: &d)
        #expect(!turning && turned)
        #expect(d.turnDegrees > 1 && d.tiltChangeDegrees < 0.05)
        // Turned there and back: no net move.
        var (e, n) = watching()
        _ = n.read(0.1, rate: (g.x * 0.3, g.y * 0.3, g.z * 0.3), into: &e)
        _ = n.read(0.1, rate: (-g.x * 0.3, -g.y * 0.3, -g.z * 0.3), into: &e)
        let backAgain = n.read(1, into: &e)
        #expect(!backAgain)
    }

    @Test func notWatchingUntilCalibrated() {
        var d = PhoneMovedDetector()
        #expect(!d.isWatching)
        let moved = d.add(MotionReading(gravity: (1, 0, 0), rotationRate: (3, 3, 3), time: 1))
        #expect(!moved)
    }
}

// MARK: - Accuracy work: ball type, gravity, raise the phone, calibration segments

@Suite("Live mode: accuracy improvements")
struct LiveAccuracyTests {
    @Test func knowingTheBallNarrowsItsTermAndUsesItsDrag() throws {
        let cal = BallSpeedTests.calibration
        let leather = SpeedFlight(speedKph: 110, verticalAccel: -8.5)
        let unknown = try BallSpeed.measure(leather.track(), calibration: cal, fps: 240).get()
        let known = try BallSpeed.measure(leather.track(), calibration: cal, fps: 240, ballType: .leather).get()
        #expect(abs(known.kph - unknown.kph) < 0.2, "same drag either way for leather")
        #expect(known.budget.ballType < unknown.budget.ballType / 2, "\(known.budget.ballType) vs \(unknown.budget.ballType)")
        #expect(known.halfWidthKph < unknown.halfWidthKph)
        // A tennis ball flown with tennis drag: recovered with its own drag, and the truth is in the range.
        var tennis = SpeedFlight(speedKph: 100, verticalAccel: -9.0)
        tennis.ball = .tennis
        let t = try BallSpeed.measure(tennis.track(), calibration: cal, fps: 240, ballType: .tennis).get()
        #expect(abs(t.kph - 100) < 2.0 && t.lowKph <= 100 && 100 <= t.highKph, "\(t.kph) \(t.lowKph)–\(t.highKph)")
        #expect(BallKind(.tennis) == .tennis && BallKind.tennis.radiusM < BallKind.leather.radiusM)
    }

    @Test func gravityIsUsedOnlyWhenItAgreesWithTheTaps() throws {
        let pitch = SyntheticPitch()
        let taps = pitch.taps(noise: 1.0)
        // The synthetic camera's true gravity, in camera axes.
        let down = pitch.camera.rotation * Vec3(0, 0, -1)
        let good = try PitchCalibration.fit(taps, width: 1080, height: 1920, checkedGravity: [down.x, down.y, down.z])
        #expect(good.usedGravity)
        let plain = try PitchCalibration.fit(taps, width: 1080, height: 1920)
        #expect(abs(good.camera.tiltDegrees - pitch.camera.tiltDegrees) <= abs(plain.camera.tiltDegrees - pitch.camera.tiltDegrees) + 0.05)
        // A motion sensor 4° off the camera disagrees with the taps: dropped.
        let off = 4.0 * .pi / 180
        let wrong = [down.x, down.y * cos(off) - down.z * sin(off), down.y * sin(off) + down.z * cos(off)]
        #expect(!(try PitchCalibration.fit(taps, width: 1080, height: 1920, checkedGravity: wrong)).usedGravity)
        #expect(!(try PitchCalibration.fit(taps, width: 1080, height: 1920, checkedGravity: nil)).usedGravity)
    }

    @Test func aLowPhoneIsAskedToGoHigher() throws {
        let low = try PitchCalibration.fit(SyntheticPitch().taps(), width: 1080, height: 1920)
        #expect(abs(low.camera.heightM - 1.45) < 0.05 && low.shouldRaiseThePhone)
        let high = try PitchCalibration.fit(SyntheticPitch(centre: (0.05, -3.4, 2.3)).taps(), width: 1080, height: 1920)
        #expect(!high.shouldRaiseThePhone)
    }

    @Test func eachBallIsMeasuredWithTheCalibrationInForceAndMovedStretchesSaySo() async throws {
        var f1 = LiveDetectorTests.flight, f2 = LiveDetectorTests.flight
        f1.releaseTime = 3.0
        f2.releaseTime = 8.0
        let src = SyntheticBallSource(pitch: smallPitch, flights: [f1, f2], duration: 10.5)
        let cal = smallPitch.contractCalibration(noise: 0.3)
        var context = ballContext(calibration: cal, duration: 10.5)
        // Calibrated at the start; the phone moved at 6 s and wasn't recalibrated.
        context.calibrationSegments = [CalibrationSegment(start: 0, calibration: cal), CalibrationSegment(start: 6, calibration: nil)]
        let s = try await BallAnalysis.run(url: URL(fileURLWithPath: "/dev/null"), context: context, source: src,
                                           zones: try contractZones(), thresholds: smallThresholds)
        #expect(s.skipped == nil)
        #expect(s.deliveries.count == 1 && abs((s.deliveries.first?.ball.release ?? 0) - 3.0) < 0.1)
        #expect(s.uncalibrated == [BallSession.UncalibratedStretch(range: 6..<10.5, reason: .noCalibration)])
        // Recalibrated at 7 s: the second ball is measured, with segment 2.
        context.calibrationSegments.append(CalibrationSegment(start: 7, calibration: cal))
        let again = try await BallAnalysis.run(url: URL(fileURLWithPath: "/dev/null"), context: context, source: src,
                                               zones: try contractZones(), thresholds: smallThresholds)
        #expect(again.deliveries.map(\.segment) == [0, 2])
        #expect(again.uncalibrated.map(\.range) == [6..<7])
        // No usable calibration anywhere: skipped, as before.
        context.calibrationSegments = [CalibrationSegment(start: 0, calibration: nil)]
        let none = try await BallAnalysis.run(url: URL(fileURLWithPath: "/dev/null"), context: context, source: src,
                                              zones: try contractZones(), thresholds: smallThresholds)
        #expect(none.skipped == .noCalibration)
    }

    @Test func theResultNamesBallsInAMovedStretch() throws {
        let pose = PoseGoldenFixtureTests.goldenResult()
        let starts = pose.deliveries.map(\.timing.start)
        let movedFrom = starts[starts.count - 3]
        let found = [OnDeviceCombineTests.ball(starts[0] + 1.9, length: 6.2, speed: 112.4)]
        var context = AnalysisContext(sessionId: "s", mode: .nets, battingHand: .right, captureProfile: .tripodNets,
                                      cameraPosition: .behindBowler, bowlers: [Bowler(id: "bwl_1", type: .pace)],
                                      calibration: SyntheticPitch().contractCalibration())
        context.video = VideoMetadata(durationSeconds: 80, width: 1080, height: 1920, fps: 240, fileSizeBytes: 1)
        var p = pose
        p.input.durationSeconds = 80
        let r = OnDeviceAnalysis.combine(pose: p, ball: BallSession(deliveries: found, candidatesChecked: 2,
                                                                    uncalibrated: [.init(range: movedFrom..<80, reason: .noCalibration)]),
                                         context: context)
        let w = try #require(r.warnings.first { $0.code == .cameraMoving })
        #expect(w.message.contains("the phone had moved and wasn't recalibrated"))
        let named = LengthStrip.ballNumbers(in: w.message)
        #expect(named.count == 3, "\(w.message)")
        let speeds = try #require(SpeedSummary.make(result: r))
        #expect(named.allSatisfy { n in speeds.unmeasured.first { $0.index == n }?.reason == .phoneMoved })
        let strip = try #require(LengthStrip.make(result: r, zones: try contractZones()))
        #expect(named.allSatisfy { n in strip.unmeasured.first { $0.index == n }?.reason == .phoneMoved })
        #expect(OnDeviceAnalysis.clock(65) == "1:05")
    }
}
