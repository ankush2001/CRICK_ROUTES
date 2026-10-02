#!/usr/bin/env python3
"""Run the whole prototype on one clip: scan -> candidates -> ball tracks.

  python run_clip.py VIDEO --work WORK_DIR

Writes WORK_DIR/scan.npz (skipped if present), WORK_DIR/candidates.json and one
WORK_DIR/<id>.json ball track per candidate, then prints a summary table.
Everything goes to WORK_DIR (use $TMPDIR/cr-speed); nothing is written to the repo.
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--work", required=True)
    args = ap.parse_args()
    os.makedirs(args.work, exist_ok=True)
    py = sys.executable
    scan = os.path.join(args.work, "scan.npz")
    if not os.path.exists(scan):
        subprocess.run([py, os.path.join(HERE, "motion_scan.py"), args.video, "--out", scan, "--every", "8"],
                       check=True)
    cand_path = os.path.join(args.work, "candidates.json")
    subprocess.run([py, os.path.join(HERE, "find_deliveries.py"), scan, "--out", cand_path], check=True)
    cands = json.load(open(cand_path))["candidates"]
    rows = []
    for c in cands:
        a, b = c["track_window"]
        out = os.path.join(args.work, f"{c['id']}.json")
        if not os.path.exists(out):
            subprocess.run([py, os.path.join(HERE, "track_ball.py"), args.video, "--start", str(a),
                            "--dur", str(round(b - a, 2)), "--out", out], check=True)
        r = json.load(open(out))
        ball = r["ball"]
        rows.append((c["id"], a, len(ball) if ball else 0,
                     ball[0]["t"] if ball else None, ball[-1]["t"] if ball else None))
    print(f"{'id':5} {'window':>8} {'frames':>6} {'first':>9} {'last':>9}")
    for r in rows:
        print(f"{r[0]:5} {r[1]:8.2f} {r[2]:6d} {r[3] or 0:9.3f} {r[4] or 0:9.3f}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
