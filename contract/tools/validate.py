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
    if doc["engine"]["isSimulated"] and not any(w["code"] == "SIMULATED_DATA" for w in doc["warnings"]):
        errs.append("simulated engine must emit SIMULATED_DATA warning")
    return errs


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


def main() -> int:
    result_v = Draft202012Validator(load(ROOT / "schema/analysis-result.schema.json"), format_checker=FormatChecker())
    zone_v = Draft202012Validator(load(ROOT / "schema/zone-config.schema.json"))
    failures = 0

    for path, validator, semantic in (
        *[(p, result_v, semantic_result_errors) for p in sorted((ROOT / "fixtures").glob("*.json"))],
        *[(p, zone_v, semantic_zone_errors) for p in sorted((ROOT / "config").glob("zones.*.json"))],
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

    print(f"\n{'FAILED' if failures else 'PASSED'}: {failures} file(s) with errors")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
