import Foundation
@testable import CREngines

/// Builds synthetic body-pose sequences: a stick-figure batter filmed side-on, standing in a
/// stance, then responding to each "ball" in a scripted way. Deterministic (seeded jitter).
///
/// Units: normalised image coordinates of a 1280×720 frame (x right, y down). The figure's
/// leg (hip → knee → ankle) is about 0.30 tall, its torso (neck → hip centre) 0.20.
struct SyntheticBatter {
    /// One scripted response.
    struct Response {
        /// Front foot along the pitch, leg lengths (+ = towards the bowler).
        var front = 0.0
        /// Back foot along the pitch, leg lengths (+ = towards the bowler).
        var back = 0.0
        /// Head relative to the hips, torso lengths along x (sway) at the shot.
        var headSway = 0.0
        /// Upper body shift along x at the shot, leg lengths (+ = towards the bowler), with feet kept.
        var lean = 0.0
        /// Seconds after the onset at which the back foot starts (to script which foot moves first).
        var backDelay = 0.0

        static let forwardPress = Response(front: 0.35)
        static let backFoot = Response(back: -0.3, backDelay: 0)
        static let stillFeet = Response()
    }

    var fps = 15.0
    /// +1: bowler on image-right (right-hander filmed from the off side).
    var bowlerSign = 1.0
    var x0 = 0.5
    /// Detector confidence of every joint.
    var jointConfidence = 0.9
    var jitter = 0.0015
    var stanceSeconds = 2.5
    var leadIn = 1.0
    /// Also draw a second, smaller person (a keeper) at this x.
    var keeperX: Double?

    let aspect = 1280.0 / 720.0
    let leg = 0.30

    /// Timeline per delivery: stance, 0.3 s movement into the shot, 0.4 s hold, 1.2 s reset.
    func sequence(_ responses: [Response]) -> PoseSequence {
        let perBall = stanceSeconds + 0.3 + 0.4 + 1.2
        let duration = leadIn + perBall * Double(responses.count) + 1.5
        var rng = SeededRandom(seed: 42)
        var frames: [PoseFrame] = []
        var t = 0.0
        while t < duration {
            let state = pose(at: t, responses, perBall: perBall)
            var people = [person(state, rng: &rng)]
            if let keeperX {
                people.append(keeper(at: keeperX, rng: &rng))
            }
            frames.append(PoseFrame(time: t, people: people))
            t += 1 / fps
        }
        return PoseSequence(frames: frames, sampleRate: fps, videoFPS: 30, width: 1280, height: 720, durationSeconds: duration)
    }

    /// Expected onsets (end of each stance), for tests.
    func onsets(count: Int) -> [Double] {
        let perBall = stanceSeconds + 0.3 + 0.4 + 1.2
        return (0..<count).map { leadIn + Double($0) * perBall + stanceSeconds }
    }

    struct State { var front = 0.0, back = 0.0, headSway = 0.0, lean = 0.0, swing = 0.0 }

    func pose(at t: Double, _ responses: [Response], perBall: Double) -> State {
        guard t >= leadIn else { return State() }
        let k = Int((t - leadIn) / perBall)
        guard k < responses.count else { return State() }
        let r = responses[k]
        let local = t - leadIn - Double(k) * perBall - stanceSeconds
        func ramp(_ from: Double, _ len: Double) -> Double { min(1, max(0, (local - from) / len)) }
        if local < 0 { return State() }                          // stance
        let into = ramp(0, 0.3)                                   // movement into the shot
        let reset = ramp(0.7, 1.2)                                // back to the stance
        let amount = into * (1 - reset)
        let backAmount = ramp(r.backDelay, 0.3) * (1 - reset)
        return State(front: r.front * amount, back: r.back * backAmount, headSway: r.headSway * amount,
                     lean: r.lean * amount, swing: amount)
    }

    func person(_ s: State, rng: inout SeededRandom) -> PosePerson {
        let d = bowlerSign
        let frontX = x0 + d * (0.10 + s.front * leg) / aspect
        let backX = x0 + d * (-0.10 + s.back * leg) / aspect
        let hipX = (frontX + backX) / 2 + d * s.lean * leg / aspect
        let hipY = 0.52
        let neckX = hipX + d * s.lean * 0.5 * leg / aspect
        let headX = neckX + d * 0.02 / aspect + s.headSway * 0.20 / aspect
        // Wrists sweep 0.3 across and 0.15 up during the shot.
        let wristX = hipX + d * (0.04 + 0.30 * s.swing) / aspect
        let wristY = 0.45 - 0.15 * s.swing
        var j: [PoseJoint: (Double, Double)] = [
            .nose: (headX, 0.25), .leftEye: (headX - 0.004, 0.24), .rightEye: (headX + 0.004, 0.24),
            .leftEar: (headX - 0.012, 0.25), .rightEar: (headX + 0.012, 0.25),
            .neck: (neckX, 0.32), .leftShoulder: (neckX - 0.02, 0.33), .rightShoulder: (neckX + 0.02, 0.33),
            .leftElbow: (wristX - 0.02, 0.40), .rightElbow: (wristX + 0.02, 0.40),
            .leftWrist: (wristX, wristY), .rightWrist: (wristX + 0.01, wristY),
            .root: (hipX, hipY), .leftHip: (hipX - 0.015, hipY), .rightHip: (hipX + 0.015, hipY),
        ]
        // Front leg is the "left" leg for a right-hander; which is which doesn't matter to the maths.
        j[.leftKnee] = ((hipX + frontX) / 2, 0.67)
        j[.leftAnkle] = (frontX, 0.82)
        j[.rightKnee] = ((hipX + backX) / 2, 0.67)
        j[.rightAnkle] = (backX, 0.82)
        var joints: [PoseJoint: PoseKeypoint] = [:]
        for name in PoseJoint.allCases {   // fixed order: the jitter must not depend on hashing
            guard let p = j[name] else { continue }
            joints[name] = PoseKeypoint(x: p.0 + rng.next(jitter), y: p.1 + rng.next(jitter), confidence: jointConfidence)
        }
        return PosePerson(joints: joints)
    }

    /// A crouched keeper: shorter, further along the pitch.
    func keeper(at x: Double, rng: inout SeededRandom) -> PosePerson {
        var joints: [PoseJoint: PoseKeypoint] = [:]
        let pts: [PoseJoint: (Double, Double)] = [
            .nose: (x, 0.55), .neck: (x, 0.6), .root: (x, 0.7), .leftHip: (x - 0.01, 0.7), .rightHip: (x + 0.01, 0.7),
            .leftKnee: (x - 0.02, 0.76), .rightKnee: (x + 0.02, 0.76), .leftAnkle: (x - 0.02, 0.82), .rightAnkle: (x + 0.02, 0.82),
        ]
        for name in PoseJoint.allCases {
            guard let p = pts[name] else { continue }
            joints[name] = PoseKeypoint(x: p.0 + rng.next(jitter), y: p.1 + rng.next(jitter), confidence: 0.8)
        }
        return PosePerson(joints: joints)
    }

    /// A video with nobody in it: frames with no people.
    static func empty(seconds: Double, fps: Double = 15) -> PoseSequence {
        let frames = stride(from: 0.0, to: seconds, by: 1 / fps).map { PoseFrame(time: $0, people: []) }
        return PoseSequence(frames: frames, sampleRate: fps, videoFPS: 30, width: 1280, height: 720, durationSeconds: seconds)
    }
}

/// Small deterministic generator (SplitMix64) for jitter.
struct SeededRandom {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func nextUInt() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    /// Uniform in -amplitude...amplitude.
    mutating func next(_ amplitude: Double) -> Double {
        (Double(nextUInt() % 1_000_000) / 1_000_000 * 2 - 1) * amplitude
    }
}
