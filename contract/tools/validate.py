#!/usr/bin/env python3
"""Validate contract fixtures and zone configs.

Usage:  pip install -r contract/tools/requirements.txt
        python3 contract/tools/validate.py

Checks JSON Schema conformance plus semantic rules the schema cannot express.
Exits non-zero on any failure (suitable for CI).
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

from jsonschema import Draft202012Validator, FormatChecker

ROOT = Path(__file__).resolve().parents[1]


def load(p: Path):
    return json.loads(p.read_text())


def semantic_result_errors(doc: dict) -> list[str]:
    errs = []
    ids = set()
    bowler_ids = {b["id"] for b in doc["context"]["bowlers"]}
    caps = set(doc["engine"]["capabilities"])
    prev_end = -1.0
    for i, d in enumerate(doc["deliveries"], start=1):
        tag = f"delivery {d['id']}"
        if d["index"] != i:
            errs.append(f"{tag}: index {d['index']} != position {i}")
        if d["id"] in ids:
            errs.append(f"{tag}: duplicate id")
        ids.add(d["id"])
        if "bowlerId" in d and d["bowlerId"] not in bowler_ids:
            errs.append(f"{tag}: unknown bowlerId {d['bowlerId']}")
        t = d["timing"]
        order = [t[k] for k in ("start", "release", "bounce", "contact", "end") if k in t]
        if order != sorted(order):
            errs.append(f"{tag}: timing not monotonic {t}")
        if t["start"] < prev_end:
            errs.append(f"{tag}: overlaps previous delivery")
        prev_end = t["end"]
        if t["end"] > doc["input"]["durationSeconds"]:
            errs.append(f"{tag}: ends after video duration")
        if "pitch" in d.get("ball", {}) and "PITCH_LOCATION" not in caps:
            errs.append(f"{tag}: pitch present but engine lacks PITCH_LOCATION")
        if "speedKph" in d.get("ball", {}) and "BALL_SPEED" not in caps:
            errs.append(f"{tag}: speedKph present but engine lacks BALL_SPEED")
        if d.get("movement") and "POSE" not in caps:
            errs.append(f"{tag}: movement present but engine lacks POSE")
        if "frontFootStrideLegLengths" in d.get("movement", {}) and doc["analysisVersion"] == "1.0":
            errs.append(f"{tag}: frontFootStrideLegLengths needs analysisVersion 1.1")
        ball = d.get("ball", {})
        if "lengthM" in ball:
            if "PITCH_LOCATION" not in caps:
                errs.append(f"{tag}: lengthM present but engine lacks PITCH_LOCATION")
            if doc["analysisVersion"] in ("1.0", "1.1"):
                errs.append(f"{tag}: lengthM needs analysisVersion 1.2")
            if "pitch" in ball and abs(ball["pitch"]["value"]["y"] - ball["lengthM"]["value"]) > 0.01:
                errs.append(f"{tag}: lengthM disagrees with pitch.y")
            if "bounce" not in t:
                errs.append(f"{tag}: lengthM without a bounce time")
        errs += speed_errors(doc, d, tag)
        if not doc["engine"]["isSimulated"]:
            simulated = [path for path, src in sources(d) if src == "SIMULATED"]
            if simulated:
                errs.append(f"{tag}: non-simulated engine has SIMULATED values: {', '.join(simulated)}")
    if doc["engine"]["isSimulated"] and not any(w["code"] == "SIMULATED_DATA" for w in doc["warnings"]):
        errs.append("simulated engine must emit SIMULATED_DATA warning")
    if not doc["engine"]["isSimulated"] and any(w["code"] == "SIMULATED_DATA" for w in doc["warnings"]):
        errs.append("non-simulated engine must not emit SIMULATED_DATA warning")
    v12 = doc["analysisVersion"] not in ("1.0", "1.1")
    new_warnings = {"BOUNCE_NOT_FOUND", "BALL_OUT_OF_FRAME", "STUMPS_NOT_VISIBLE"}
    if not v12 and any(w["code"] in new_warnings for w in doc["warnings"]):
        errs.append("warnings BOUNCE_NOT_FOUND / BALL_OUT_OF_FRAME / STUMPS_NOT_VISIBLE need analysisVersion 1.2")
    cal = doc["input"].get("calibration") or {}
    if cal.get("method") == "TAP_STUMPS_BOTH_ENDS" and ("extraImagePoints" not in cal or not v12):
        errs.append("TAP_STUMPS_BOTH_ENDS needs extraImagePoints and analysisVersion 1.2")
    if "extraImagePoints" in cal and cal.get("method") != "TAP_STUMPS_BOTH_ENDS":
        errs.append("extraImagePoints is only for TAP_STUMPS_BOTH_ENDS")
    errs += capture_errors(doc)
    if not v13(doc) and any(w["code"] == "SPEED_NOT_MEASURABLE" for w in doc["warnings"]):
        errs.append("warning SPEED_NOT_MEASURABLE needs analysisVersion 1.3")
    v14 = doc["analysisVersion"] not in ("1.0", "1.1", "1.2", "1.3")
    if not v14 and any(w["code"] == "BATTER_NOT_VISIBLE" for w in doc["warnings"]):
        errs.append("warning BATTER_NOT_VISIBLE needs analysisVersion 1.4")
    for d in doc["deliveries"]:
        if "movementGap" in d and not v14:
            errs.append(f"delivery {d['id']}: movementGap needs analysisVersion 1.4")
        if "movementGap" in d and "movement" in d:
            errs.append(f"delivery {d['id']}: movementGap says why movement is missing, so never both")
    for m in doc.get("metrics", []):
        unknown = set(m["evidenceDeliveryIds"]) - ids
        if unknown:
            errs.append(f"metric {m['id']}: unknown evidence deliveries {sorted(unknown)}")
    return errs


def v13(doc: dict) -> bool:
    return doc["analysisVersion"] not in ("1.0", "1.1", "1.2")


def speed_errors(doc: dict, d: dict, tag: str) -> list[str]:
    """1.3: speed ranges and methods. A measured speed is never a bare number."""
    errs = []
    ball, t = d.get("ball", {}), d["timing"]
    rng, method = ball.get("speedRangeKph"), ball.get("speedMethod")
    if (rng is not None or method is not None) and not v13(doc):
        errs.append(f"{tag}: speedRangeKph / speedMethod need analysisVersion 1.3")
    if (rng is not None or method is not None) and "speedKph" not in ball:
        errs.append(f"{tag}: speedRangeKph / speedMethod without speedKph")
    if rng is not None and "speedKph" in ball:
        lo, hi = rng
        if not lo <= ball["speedKph"]["value"] <= hi:
            errs.append(f"{tag}: speedKph {ball['speedKph']['value']} outside its range {rng}")
    if "speedKph" in ball and v13(doc) and not doc["engine"]["isSimulated"] and rng is None:
        errs.append(f"{tag}: a measured speedKph needs speedRangeKph (never a bare number)")
    if method == "BOUNCE_FIT" and ("bounce" not in t or "release" not in t):
        errs.append(f"{tag}: a BOUNCE_FIT speed needs release and bounce times")
    return errs


def capture_errors(doc: dict) -> list[str]:
    """1.3: input.capture (Camera Link) and the LENS_NOT_CORRECTED warning."""
    errs = []
    v13 = doc["analysisVersion"] not in ("1.0", "1.1", "1.2")
    cap = doc["input"].get("capture")
    if cap is not None and not v13:
        errs.append("input.capture needs analysisVersion 1.3")
    if not v13 and any(w["code"] == "LENS_NOT_CORRECTED" for w in doc["warnings"]):
        errs.append("warning LENS_NOT_CORRECTED needs analysisVersion 1.3")
    if cap:
        rec, file = cap.get("recordedFps"), cap.get("fileFps")
        if rec is not None and abs(doc["input"]["fps"] - rec) > 0.01:
            errs.append(f"input.fps {doc['input']['fps']} must equal capture.recordedFps {rec}")
        if rec is not None and file is not None and rec + 0.01 < file:
            errs.append(f"capture.recordedFps {rec} is below fileFps {file}")
    return errs


def sources(node, path=""):
    """Yields (path, source) for every measured value inside a delivery."""
    if isinstance(node, dict):
        if "source" in node and "confidence" in node:
            yield path, node["source"]
        for k, v in node.items():
            yield from sources(v, f"{path}.{k}" if path else k)


def semantic_zone_errors(cfg: dict) -> list[str]:
    errs = []
    for axis in ("length", "line"):
        bands = cfg[axis]
        if bands[0]["minM"] is not None:
            errs.append(f"{axis}: first band must be unbounded below (minM null)")
        if bands[-1]["maxM"] is not None:
            errs.append(f"{axis}: last band must be unbounded above (maxM null)")
        for a, b in zip(bands, bands[1:]):
            if a["maxM"] != b["minM"]:
                errs.append(f"{axis}: gap/overlap between {a['zone']} and {b['zone']}")
            if a["minM"] is not None and a["maxM"] <= a["minM"]:
                errs.append(f"{axis}: {a['zone']} has max <= min")
        zones = [b["zone"] for b in bands]
        if len(zones) != len(set(zones)):
            errs.append(f"{axis}: duplicate zone")
    return errs


KNOWN_METRIC_KINDS = {
    "LENGTH_MATCHED_MOVEMENT", "SHARE_AT_OR_ABOVE", "CONTACT_SUCCESS", "SHOT_SELECTION", "DIRECTION_DISTRIBUTION",
}


def semantic_analytics_errors(config_dir: Path) -> list[str]:
    """Cross-file checks for patterns, metrics and drills: unique ids, and every referenced id exists."""
    errs = []
    patterns = load(config_dir / "patterns.v1.json")
    metrics = load(config_dir / "metrics.v1.json")
    drills = load(config_dir / "drills.v1.json")

    def unique(kind: str, ids: list[str]) -> set[str]:
        seen = set()
        for i in ids:
            if i in seen:
                errs.append(f"{kind}: duplicate id {i}")
            seen.add(i)
        return seen

    drill_ids = unique("drills", [d["id"] for d in drills["drills"]])
    metric_ids = unique("metrics", [m["id"] for m in metrics["metrics"]])
    unique("patterns", [r["id"] for r in patterns["rules"]])

    for r in patterns["rules"]:
        if r["drillId"] not in drill_ids:
            errs.append(f"pattern {r['id']}: unknown drill {r['drillId']}")
    for m in metrics["metrics"]:
        if m["kind"] not in KNOWN_METRIC_KINDS:
            errs.append(f"metric {m['id']}: unknown kind {m['kind']}")
        if not m["drillIds"]:
            errs.append(f"metric {m['id']}: no drills")
        for d in m["drillIds"]:
            if d not in drill_ids:
                errs.append(f"metric {m['id']}: unknown drill {d}")
        if "overall" in m["id"]:
            errs.append(f"metric {m['id']}: there is no overall score")
    for d in drills["drills"]:
        for field in ("title", "focus", "why", "setup", "target"):
            if not d.get(field):
                errs.append(f"drill {d['id']}: empty {field}")
        if len(d.get("steps", [])) < 3:
            errs.append(f"drill {d['id']}: needs at least 3 steps")
        for m in d.get("improvesMetricIds", []):
            if m not in metric_ids:
                errs.append(f"drill {d['id']}: unknown metric {m}")
    if not 0 < metrics["defaultMinConfidence"] <= 1:
        errs.append("metrics: defaultMinConfidence must be in (0, 1]")
    if metrics["defaultMinSamples"] < 1:
        errs.append("metrics: defaultMinSamples must be >= 1")
    return errs


def semantic_accuracy_errors(doc: dict) -> list[str]:
    """accuracy.v1.json (written by `make eval`): counts add up and intervals hold the agreement."""
    errs = []
    ids = set()
    for m in doc["metrics"]:
        tag = f"metric {m['id']}"
        if m["id"] in ids:
            errs.append(f"{tag}: duplicate id")
        ids.add(m["id"])
        if m["agreed"] > m["n"]:
            errs.append(f"{tag}: agreed {m['agreed']} > n {m['n']}")
        if m["id"] != "delivery_precision" and m["n"] + m["labelCantTell"] + m["engineNotMeasurable"] > m["labelled"]:
            errs.append(f"{tag}: n + can't tell + not measurable exceed labelled")
        if m["n"] > 0:
            if m.get("low") is None or m.get("high") is None:
                errs.append(f"{tag}: n > 0 needs a 95% interval")
            elif not m["low"] - 1e-9 <= m["agreed"] / m["n"] <= m["high"] + 1e-9:
                errs.append(f"{tag}: agreement outside its interval")
        elif m.get("low") is not None:
            errs.append(f"{tag}: interval without data")
    return errs


def main() -> int:
    result_v = Draft202012Validator(load(ROOT / "schema/analysis-result.schema.json"), format_checker=FormatChecker())
    zone_v = Draft202012Validator(load(ROOT / "schema/zone-config.schema.json"))
    accuracy_v = Draft202012Validator(load(ROOT / "schema/accuracy.schema.json"), format_checker=FormatChecker())
    failures = 0

    for path, validator, semantic in (
        *[(p, result_v, semantic_result_errors) for p in sorted((ROOT / "fixtures").glob("*.json"))],
        *[(p, zone_v, semantic_zone_errors) for p in sorted((ROOT / "config").glob("zones.*.json"))],
        *[(p, accuracy_v, semantic_accuracy_errors) for p in sorted((ROOT / "config").glob("accuracy.*.json"))],
    ):
        doc = load(path)
        errs = [f"schema: {e.json_path}: {e.message}" for e in validator.iter_errors(doc)]
        if not errs:
            errs = semantic(doc)
        rel = path.relative_to(ROOT.parent)
        if errs:
            failures += 1
            print(f"FAIL {rel}")
            for e in errs[:20]:
                print(f"     {e}")
        else:
            print(f"ok   {rel}")

    analytics_errs = semantic_analytics_errors(ROOT / "config")
    if analytics_errs:
        failures += 1
        print("FAIL contract/config (patterns + metrics + drills)")
        for e in analytics_errs[:20]:
            print(f"     {e}")
    else:
        print("ok   contract/config (patterns + metrics + drills cross-references)")

    print(f"\n{'FAILED' if failures else 'PASSED'}: {failures} file(s) with errors")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
