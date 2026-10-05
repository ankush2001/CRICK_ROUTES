#!/usr/bin/env python3
"""Generate deterministic AnalysisResult fixtures for the Crick Routes contract.

Both native MockAnalyticsEngines *replay* these files instead of each owning a
generator, so iOS and Android always show identical simulated sessions.

Usage:  python3 contract/tools/generate_fixtures.py
Output: contract/fixtures/*.json  (overwritten; same seed -> byte-identical)

Every value produced here is source=SIMULATED except outcome labels, which
model what a batter would tap in the Review Deck (source=USER_LABELED).
"""
from __future__ import annotations

import json
import math
import random
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
FIXTURES = ROOT / "fixtures"
PITCH_LENGTH_M = 20.12
RELEASE_TO_STUMPS_M = 18.9     # typical release point to batting stumps
CONTACT_Y_M = 1.0              # typical contact point in front of stumps

SHOT_INTENT = {
    "LEAVE": "LEAVE",
    "FORWARD_DEFENCE": "DEFEND", "BACK_DEFENCE": "DEFEND",
}
# Degrees from straight, positive = off side (batter frame).
SHOT_DIRECTION = {
    "COVER_DRIVE": (55, 12), "STRAIGHT_DRIVE": (0, 8), "ON_DRIVE": (-22, 8),
    "SQUARE_DRIVE": (85, 10), "BACK_FOOT_PUNCH": (60, 15), "CUT": (100, 12),
    "LATE_CUT": (140, 10), "PULL": (-95, 15), "HOOK": (-120, 15),
    "FLICK": (-50, 12), "GLANCE": (-145, 10), "LOFTED_DRIVE": (10, 20),
    "FORWARD_DEFENCE": (5, 25), "BACK_DEFENCE": (0, 25), "SWEEP": (-90, 15),
}


@dataclass
class Scenario:
    file: str
    session_id: str
    seed: int
    deliveries: int
    status: str
    batting_hand: str = "RIGHT"
    capture_profile: str = "TRIPOD_NETS"
    # Contract 1.3 (Camera Link): where the video came from. Present only on scenarios that set it.
    capture: dict | None = None
    camera: str = "SIDE_ON_OFF"
    fps: float = 120.0
    width: int = 1920
    height: int = 1080
    mode: str = "NETS"
    bowlers: list = field(default_factory=list)
    calibrated: bool = True
    pitch_conf: tuple = (0.75, 0.95)
    pose_conf: tuple = (0.70, 0.90)
    shot_conf: tuple = (0.62, 0.92)
    has_pitch: bool = True
    has_speed: bool = True
    label_rate: float = 0.65
    warnings: list = field(default_factory=list)
    failure: dict | None = None
    created_at: str = "2026-09-20T17:30:00Z"


def r3(v: float) -> float:
    return round(v, 3)


def pick(rng: random.Random, weights: dict[str, float]) -> str:
    keys = list(weights)
    return rng.choices(keys, weights=[weights[k] for k in keys])[0]


def conf(rng: random.Random, band: tuple) -> float:
    return r3(rng.uniform(*band))


def measured(value, confidence: float, source: str = "SIMULATED") -> dict:
    return {"value": value, "confidence": confidence, "source": source}


# --- Bowling plan -----------------------------------------------------------

PACE_LENGTH = {"YORKER": (0.3, 2.0, 0.08), "FULL": (2.0, 4.0, 0.20), "GOOD": (4.0, 7.0, 0.36),
               "BACK_OF_LENGTH": (7.0, 9.0, 0.22), "SHORT": (9.0, 12.5, 0.14)}
SPIN_LENGTH = {"YORKER": (0.3, 1.5, 0.05), "FULL": (1.5, 3.5, 0.30), "GOOD": (3.5, 5.5, 0.42),
               "BACK_OF_LENGTH": (5.5, 7.0, 0.16), "SHORT": (7.0, 9.0, 0.07)}
LINE = {"DOWN_LEG": (-0.55, -0.20, 0.06), "LEG_STUMP": (-0.20, -0.05, 0.10), "MIDDLE": (-0.05, 0.05, 0.14),
        "OFF_STUMP": (0.05, 0.20, 0.30), "OUTSIDE_OFF": (0.20, 0.50, 0.30), "WIDE_OUTSIDE_OFF": (0.50, 0.95, 0.10)}


def sample_zone(rng, table):
    zone = pick(rng, {k: v[2] for k, v in table.items()})
    lo, hi, _ = table[zone]
    return zone, rng.uniform(lo, hi)


# --- Simulated batter ---------------------------------------------------------
# Built-in tendencies (so the weakness rules have genuine signal to find):
#  1. Good length in the off-stump channel: plays at too many, often late.
#  2. Back of length: commits forward too often -> late / cramped.
#  3. Strong driver of full balls; comfortable off the pads.

def respond(rng, length, line, is_spin):
    channel = line in ("OFF_STUMP", "OUTSIDE_OFF")
    wide = line == "WIDE_OUTSIDE_OFF"

    # Leave decision
    leave_p = 0.0
    if wide:
        leave_p = 0.70
    elif line == "OUTSIDE_OFF":
        leave_p = 0.15 if length == "GOOD" else 0.35
    elif length == "SHORT" and line in ("MIDDLE", "LEG_STUMP"):
        leave_p = 0.20  # sway / duck
    leaving = rng.random() < leave_p

    # Initial movement
    if length in ("YORKER", "FULL"):
        movement = pick(rng, {"FORWARD": 0.85, "NONE": 0.10, "ACROSS": 0.05})
    elif length == "GOOD":
        movement = pick(rng, {"FORWARD": 0.72, "BACK": 0.12, "NONE": 0.10, "ACROSS": 0.06})
    elif length == "BACK_OF_LENGTH":
        movement = pick(rng, {"FORWARD": 0.55, "BACK": 0.35, "NONE": 0.10})  # tendency 2
    else:
        movement = pick(rng, {"BACK": 0.62, "NONE": 0.25, "FORWARD": 0.13})

    if leaving:
        shot = "LEAVE"
    elif length in ("YORKER",):
        shot = pick(rng, {"FORWARD_DEFENCE": 0.6, "STRAIGHT_DRIVE": 0.25, "FLICK": 0.15})
    elif length == "FULL":
        if line in ("OFF_STUMP", "OUTSIDE_OFF", "WIDE_OUTSIDE_OFF"):
            shot = pick(rng, {"COVER_DRIVE": 0.5, "STRAIGHT_DRIVE": 0.2, "FORWARD_DEFENCE": 0.2, "LOFTED_DRIVE": 0.1})
        else:
            shot = pick(rng, {"ON_DRIVE": 0.35, "FLICK": 0.35, "STRAIGHT_DRIVE": 0.15, "FORWARD_DEFENCE": 0.15})
        if is_spin and rng.random() < 0.15:
            shot = "SWEEP"
    elif length == "GOOD":
        if channel:
            shot = pick(rng, {"FORWARD_DEFENCE": 0.55, "COVER_DRIVE": 0.25, "BACK_DEFENCE": 0.10, "SQUARE_DRIVE": 0.10})
        else:
            shot = pick(rng, {"FORWARD_DEFENCE": 0.5, "FLICK": 0.3, "GLANCE": 0.2})
    elif length == "BACK_OF_LENGTH":
        if channel or wide:
            shot = pick(rng, {"BACK_DEFENCE": 0.35, "BACK_FOOT_PUNCH": 0.25, "FORWARD_DEFENCE": 0.25, "LATE_CUT": 0.15})
        else:
            shot = pick(rng, {"BACK_DEFENCE": 0.4, "GLANCE": 0.3, "FORWARD_DEFENCE": 0.3})
    else:  # SHORT
        if channel or wide:
            shot = pick(rng, {"CUT": 0.55, "BACK_DEFENCE": 0.25, "PULL": 0.20})
        else:
            shot = pick(rng, {"PULL": 0.55, "HOOK": 0.15, "BACK_DEFENCE": 0.30})

    # Contact timing
    if shot == "LEAVE":
        timing = None
    else:
        late_p = 0.18
        if length == "GOOD" and channel:
            late_p = 0.45                                   # tendency 1
        if length in ("BACK_OF_LENGTH", "SHORT") and movement == "FORWARD":
            late_p = 0.62                                   # tendency 2
        if length == "FULL":
            late_p = 0.10                                   # tendency 3
        roll = rng.random()
        timing = "LATE" if roll < late_p else ("EARLY" if roll < late_p + 0.08 else "ON_TIME")
        if timing == "LATE" and rng.random() < 0.25:
            timing = "MISSED"

    # Contact quality & point
    if shot == "LEAVE":
        quality, point = "NO_CONTACT", None
    elif timing == "MISSED":
        quality = "PADS" if line in ("MIDDLE", "LEG_STUMP") and rng.random() < 0.5 else "BEATEN"
        point = "BEHIND"
    elif timing == "LATE":
        quality = pick(rng, {"MIDDLED": 0.35, "THICK_EDGE": 0.25, "THIN_EDGE": 0.15, "BEATEN": 0.25})
        point = "BEHIND"
    elif timing == "EARLY":
        quality = pick(rng, {"MIDDLED": 0.55, "THICK_EDGE": 0.30, "BEATEN": 0.15})
        point = "IN_FRONT"
    else:
        quality = pick(rng, {"MIDDLED": 0.82, "THICK_EDGE": 0.12, "THIN_EDGE": 0.03, "BEATEN": 0.03})
        point = pick(rng, {"UNDER_EYES": 0.7, "IN_FRONT": 0.3})

    # Pose-derived
    head = 0.82
    if length in ("BACK_OF_LENGTH", "SHORT"):
        head -= 0.14
    if timing in ("LATE", "MISSED"):
        head -= 0.12
    head = min(1.0, max(0.0, rng.gauss(head, 0.06)))
    balance = min(1.0, max(0.0, rng.gauss(head + 0.03, 0.07)))
    stride = rng.gauss(0.72, 0.1) if movement == "FORWARD" else rng.gauss(0.15, 0.06)
    head_over = None
    if movement == "FORWARD" and length in ("YORKER", "FULL", "GOOD"):
        head_over = rng.random() < (0.85 if timing == "ON_TIME" else 0.5)

    # Runs (nets: estimated by the batter when labelling)
    runs = 0
    if quality == "MIDDLED" and shot not in ("FORWARD_DEFENCE", "BACK_DEFENCE", "LEAVE"):
        runs = int(pick(rng, {"0": 0.2, "1": 0.3, "2": 0.2, "4": 0.25, "6": 0.05 if shot in ("LOFTED_DRIVE", "PULL", "HOOK") else 0.0}))
    elif quality == "THICK_EDGE":
        runs = int(pick(rng, {"0": 0.4, "1": 0.3, "2": 0.1, "4": 0.2}))
    elif shot in ("FORWARD_DEFENCE", "BACK_DEFENCE") and quality == "MIDDLED":
        runs = 1 if rng.random() < 0.12 else 0

    dismissal = "NONE"
    if quality == "THIN_EDGE" and rng.random() < 0.55:
        dismissal = "CAUGHT"
    elif quality == "BEATEN" and line in ("OFF_STUMP", "MIDDLE") and length in ("FULL", "GOOD", "YORKER") and rng.random() < 0.35:
        dismissal = "BOWLED"
    elif quality == "PADS" and line in ("MIDDLE", "LEG_STUMP", "OFF_STUMP") and rng.random() < 0.3:
        dismissal = "LBW"

    return dict(shot=shot, movement=movement, timing=timing, quality=quality, point=point,
                head=head, balance=balance, stride=max(0.0, stride), head_over=head_over,
                runs=runs, dismissal=dismissal)


def build_delivery(rng, sc: Scenario, index: int, t_cursor: float, bowler: dict):
    is_spin = bowler["type"] == "SPIN"
    length, y = sample_zone(rng, SPIN_LENGTH if is_spin else PACE_LENGTH)
    line, x = sample_zone(rng, LINE)
    b = respond(rng, length, line, is_spin)

    speed = rng.gauss(bowler.get("nominalSpeedKph", 125), 3.5 if bowler["type"] != "MACHINE" else 1.0)
    v = speed / 3.6
    release = t_cursor + rng.uniform(2.0, 3.2)          # run-up visible before release
    bounce = release + (RELEASE_TO_STUMPS_M - y) / v
    contact = release + (RELEASE_TO_STUMPS_M - CONTACT_Y_M) / (v * 0.93)
    end = contact + rng.uniform(1.6, 2.6)

    d = {
        "id": f"{sc.session_id}_d{index:03d}",
        "index": index,
        "bowlerId": bowler["id"],
        "timing": {"start": r3(t_cursor), "release": r3(release)},
    }
    if sc.has_pitch:
        d["timing"]["bounce"] = r3(bounce)
    if b["shot"] != "LEAVE":
        d["timing"]["contact"] = r3(contact)
    d["timing"]["end"] = r3(end)

    confs = []
    ball = {}
    if sc.has_pitch:
        c = conf(rng, sc.pitch_conf)
        ball["pitch"] = measured({"x": r3(x), "y": r3(y)}, c)
        confs.append(c)
    if sc.has_speed:
        if bowler["type"] == "MACHINE":
            ball["speedKph"] = measured(float(bowler["nominalSpeedKph"]), 1.0, "USER_LABELED")
        else:
            c = r3(rng.uniform(0.45, 0.7))  # speed from single phone camera is weak
            ball["speedKph"] = measured(round(speed, 1), c)
    if ball:
        d["ball"] = ball

    pc = conf(rng, sc.pose_conf)
    confs.append(pc)
    mv = {
        "initial": measured(b["movement"], pc),
        "frontFootStrideM": measured(r3(b["stride"]), r3(pc * 0.9)),
        "headStability": measured(r3(b["head"]), r3(pc * 0.95)),
        "balanceAtContact": measured(r3(b["balance"]), r3(pc * 0.92)),
    }
    if b["head_over"] is not None:
        mv["headOverBall"] = measured(b["head_over"], r3(pc * 0.85))
    d["movement"] = mv

    contact_obj = {}
    if b["timing"]:
        c = conf(rng, sc.shot_conf)
        contact_obj["timing"] = measured(b["timing"], c)
        confs.append(c)
    if b["point"]:
        contact_obj["point"] = measured(b["point"], conf(rng, sc.pose_conf))
    contact_obj["quality"] = measured(b["quality"], conf(rng, sc.shot_conf))
    d["contact"] = contact_obj

    sc_conf = conf(rng, sc.shot_conf)
    confs.append(sc_conf)
    shot = {"type": measured(b["shot"], sc_conf)}
    if b["shot"] in SHOT_DIRECTION and b["quality"] not in ("BEATEN", "PADS", "NO_CONTACT"):
        mu, sd = SHOT_DIRECTION[b["shot"]]
        deg = max(-180.0, min(180.0, rng.gauss(mu, sd)))
        shot["directionDeg"] = measured(round(deg, 1), r3(sc_conf * 0.8))
    d["shot"] = shot

    labelled = rng.random() < sc.label_rate
    if labelled:
        d["outcome"] = {
            "runs": measured(b["runs"], 1.0, "USER_LABELED"),
            "dismissal": measured(b["dismissal"], 1.0, "USER_LABELED"),
        }
    d["overallConfidence"] = r3(sum(confs) / len(confs))
    d["reviewState"] = "CONFIRMED" if labelled else "UNREVIEWED"

    gap = rng.uniform(22, 38) if bowler["type"] != "MACHINE" else rng.uniform(12, 18)
    return d, end + gap


def build(sc: Scenario) -> dict:
    rng = random.Random(sc.seed)
    deliveries = []
    t = rng.uniform(3, 8)
    for i in range(1, sc.deliveries + 1):
        bowler = sc.bowlers[(i - 1) // 6 % len(sc.bowlers)]  # rotate bowlers per over
        d, t = build_delivery(rng, sc, i, t, bowler)
        deliveries.append(d)

    capabilities = ["DELIVERY_SEGMENTATION", "POSE", "SHOT_CLASSIFICATION", "CONTACT_ANALYSIS"]
    if sc.has_pitch:
        capabilities.insert(1, "PITCH_LOCATION")
    if sc.has_speed:
        capabilities.append("BALL_SPEED")

    overall = r3(sum(d["overallConfidence"] for d in deliveries) / len(deliveries)) if deliveries else 0.0
    duration = r3(t + 5) if deliveries else 42.0

    calibration = None
    if sc.calibrated:
        calibration = {
            "method": "TAP_4PT",
            "imagePoints": [[0.18, 0.62], [0.86, 0.58], [0.20, 0.70], [0.16, 0.55]],
            "homography": [28.4, 1.2, -5.3, 0.4, 9.8, -6.1, 0.01, 0.02, 1.0],
        }

    result = {
        "analysisVersion": "1.3" if sc.capture else "1.0",
        "engine": {"id": "mock", "version": "0.1.0", "isSimulated": True, "capabilities": capabilities},
        "sessionId": sc.session_id,
        "createdAt": sc.created_at,
        "status": sc.status,
        "input": {
            "captureProfile": sc.capture_profile, "cameraPosition": sc.camera,
            "fps": sc.fps, "width": sc.width, "height": sc.height,
            "durationSeconds": duration, "battingHand": sc.batting_hand,
            "calibration": calibration,
            **({"capture": sc.capture} if sc.capture else {}),
        },
        "context": {"mode": sc.mode, "bowlers": sc.bowlers},
        "overallConfidence": overall,
        "deliveries": deliveries,
        "warnings": [{"code": "SIMULATED_DATA",
                      "message": "This analysis was generated by the simulated engine for demonstration. It does not describe your actual batting.",
                      "affects": capabilities}] + sc.warnings,
    }
    if sc.failure:
        result["failure"] = sc.failure
    return result


PACE_A = {"id": "bwl_raj", "name": "Raj", "type": "PACE", "arm": "RIGHT", "angle": "OVER", "nominalSpeedKph": 126}
PACE_B = {"id": "bwl_tom", "name": "Tom", "type": "PACE", "arm": "LEFT", "angle": "OVER", "nominalSpeedKph": 118}
SPIN_A = {"id": "bwl_sami", "name": "Sami", "type": "SPIN", "arm": "RIGHT", "angle": "OVER", "nominalSpeedKph": 78}
MACHINE = {"id": "bwl_machine", "name": "Bowling machine", "type": "MACHINE", "nominalSpeedKph": 115}

SCENARIOS = [
    Scenario("session-nets-pace-rhb.json", "ses_nets_pace_01", seed=1101, deliveries=84,
             status="COMPLETED", bowlers=[PACE_A, PACE_B], created_at="2026-09-20T17:30:00Z"),
    Scenario("session-nets-mixed-rhb.json", "ses_nets_mixed_02", seed=2202, deliveries=66,
             status="COMPLETED", bowlers=[PACE_A, SPIN_A], created_at="2026-09-24T18:05:00Z"),
    Scenario("session-machine-lhb.json", "ses_machine_lhb_03", seed=3303, deliveries=60,
             status="COMPLETED", batting_hand="LEFT", capture_profile="HIGH_FPS", fps=240.0,
             mode="BOWLING_MACHINE", bowlers=[MACHINE], pitch_conf=(0.82, 0.97),
             created_at="2026-09-26T09:15:00Z",
             # Filmed on an Osmo Nano in 8x slow motion: the file says 30 fps, the camera recorded 240.
             capture={"source": "IMPORT", "cameraModel": "Osmo Nano", "recordedFps": 240.0, "fileFps": 30.0,
                      "lensMode": "STANDARD"}),
    Scenario("session-handheld-low-confidence.json", "ses_handheld_04", seed=4404, deliveries=38,
             status="LOW_CONFIDENCE", capture_profile="HANDHELD", camera="BEHIND_BATTER", fps=30.0,
             bowlers=[PACE_A], calibrated=False, pitch_conf=(0.25, 0.55), pose_conf=(0.45, 0.72),
             shot_conf=(0.40, 0.70), label_rate=0.3, created_at="2026-09-27T16:40:00Z",
             warnings=[
                 {"code": "LOW_FPS", "message": "Recorded at 30 fps. The ball moves about 1.2 m between frames, so bounce positions are rough estimates.", "affects": ["PITCH_LOCATION", "BALL_SPEED"]},
                 {"code": "CAMERA_MOVING", "message": "The camera moved during recording. Use a tripod or rest the phone on something stable.", "affects": ["PITCH_LOCATION", "POSE"]},
                 {"code": "NO_CALIBRATION", "message": "Pitch not calibrated. Tap the stumps and crease once to improve pitch-map accuracy.", "affects": ["PITCH_LOCATION"]},
             ]),
    Scenario("session-broadcast-partial.json", "ses_broadcast_05", seed=5505, deliveries=24,
             status="PARTIALLY_ANALYZED", capture_profile="BROADCAST", camera="BEHIND_BOWLER", fps=50.0,
             width=1280, height=720, mode="MATCH", bowlers=[PACE_A, SPIN_A], calibrated=False,
             has_pitch=False, has_speed=False, label_rate=1.0, created_at="2026-09-28T12:00:00Z",
             warnings=[
                 {"code": "NO_CALIBRATION", "message": "Broadcast camera angles change between balls, so pitch locations could not be mapped.", "affects": ["PITCH_LOCATION"]},
             ]),
    Scenario("session-insufficient-data.json", "ses_short_06", seed=6606, deliveries=4,
             status="INSUFFICIENT_DATA", bowlers=[PACE_B], created_at="2026-09-28T19:20:00Z",
             warnings=[
                 {"code": "INSUFFICIENT_DELIVERIES", "message": "Only 4 deliveries were found. Patterns need at least 12 — record a longer session.", "affects": []},
             ]),
    Scenario("session-failed-unsupported.json", "ses_failed_07", seed=7707, deliveries=0,
             status="FAILED", bowlers=[PACE_A], calibrated=False, created_at="2026-09-29T08:00:00Z",
             failure={"code": "NO_BATTER_DETECTED",
                      "message": "We couldn't find a batter in this video.",
                      "recovery": "Make sure the batter is fully in frame from head to feet, then try again."}),
]


def main() -> None:
    FIXTURES.mkdir(parents=True, exist_ok=True)
    for sc in SCENARIOS:
        path = FIXTURES / sc.file
        path.write_text(json.dumps(build(sc), indent=2, ensure_ascii=False) + "\n")
        print(f"wrote {path.relative_to(ROOT.parent)}  ({sc.deliveries} deliveries, {sc.status})")


if __name__ == "__main__":
    main()
