#!/usr/bin/env python3
"""Pass 2: turn the motion time series from motion_scan.py into candidate deliveries.

With the phone behind the bowler's stumps, a delivery has a clear signature:
the bowler runs through the *bottom* of the picture (close to the lens) while
the rest of the scene is quiet (everyone else is waiting for the ball) and the
camera itself is still. Walking about between balls, fielding and handling the
phone all move the middle and top of the frame too, or shift the whole image,
so they don't match.

Rule (per 0.5 s window, tuned on the founder's clip, see ml/speed/README.md):
  bottom quarter changed  >= 6 % of pixels   (bowler's last strides)
  top 3/8 changed         <  5 %             (far end quiet: batter waiting)
  middle changed          <  8 %
  median camera shift     <  2 px            (phone not moving)
Windows within 3 s merge into one candidate. Candidates are then confirmed by the
ball tracker (track_ball.py): a real delivery has a long, smooth ball track.

Usage:
  python find_deliveries.py WORK/scan.npz [--out WORK/candidates.json]
"""
from __future__ import annotations

import argparse
import json
import sys

import numpy as np


def find(t, shift, bands, win=0.5):
    nb = bands.shape[1]
    bot = bands[:, int(nb * 0.75):].mean(axis=1)
    mid = bands[:, int(nb * 0.375):int(nb * 0.75)].mean(axis=1)
    top = bands[:, :int(nb * 0.375)].mean(axis=1)
    hits = []
    for a in np.arange(t[0], t[-1], win):
        m = (t >= a) & (t < a + win)
        if not m.any():
            continue
        if (bot[m].max() >= 0.06 and top[m].max() < 0.05 and mid[m].max() < 0.08
                and np.median(shift[m]) < 2.0):
            hits.append((float(a), float(bot[m].max())))
    cands = []
    for a, b in hits:
        if cands and a - cands[-1]["t_end"] <= 3.0:
            cands[-1]["t_end"] = a + win
            cands[-1]["peak_bottom"] = max(cands[-1]["peak_bottom"], round(b, 3))
        else:
            cands.append({"t_start": round(a, 2), "t_end": round(a + win, 2), "peak_bottom": round(b, 3)})
    for i, c in enumerate(cands, 1):
        c["id"] = f"c{i}"
        # The ball is released within about a second of the bowler's last strides.
        c["track_window"] = [round(c["t_start"], 2), round(c["t_end"] + 1.5, 2)]
    return cands


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("scan")
    ap.add_argument("--out")
    args = ap.parse_args()
    d = np.load(args.scan)
    cands = find(d["t"], d["shift"], d["bands"])
    s = json.dumps({"candidates": cands}, indent=1)
    if args.out:
        open(args.out, "w").write(s)
    for c in cands:
        print(c)
    return 0


if __name__ == "__main__":
    sys.exit(main())
