#!/usr/bin/env python3
"""Pass 3b: follow the ball further down the pitch, guided by physics.

track_ball.py loses the ball about 9 m from release, when it is 4-6 px across and
in front of the bright pitch. Here the physics fit (speed_fit.py) predicts where the
ball must be in each next frame, and a much weaker detector looks only in a small
window around that prediction:

  D = V(t) - max(V(t-3), V(t+3)), lightly blurred; take the strongest peak within
  `--search` px of the prediction; accept it if D >= `--thr` grey levels.

Accepted points are added to the fit (refit every few frames) so the prediction
keeps improving. After the bounce the ball rises in the picture, so the
pre-bounce prediction runs away from it: points more than `gate` px off are not
fitted; six of them in a row end the search and are kept as "after" (the bounce,
the batter or clutter; check by eye).

Usage:
  python extend_track.py VIDEO --cams WORK/cams.json --setup d2 --track WORK/c4.json \
      --out WORK/c4x.json
"""
from __future__ import annotations

import argparse
import json
import sys

import cv2
import numpy as np

from speed_fit import BALLS, Camera, fit, fly
from track_ball import frame_times, stream


def extend(video, track, cam: Camera, k_drag, horizon=0.35, search=9, thr=10.0, gate=4.0, gap=3):
    b = track["ball"]
    ts = [p["t"] for p in b]
    uv = [[p["u"], p["v"]] for p in b]
    sol, *_ = fit(cam, np.array(ts), np.array(uv), k_drag)
    t0 = ts[0]
    # region to decode: the predicted path from the last point on, plus a margin
    tt = np.arange(ts[-1] - t0, ts[-1] - t0 + horizon, 1 / 240)
    tt = np.concatenate([[0.0], tt])
    q = cam.project(fly(sol.x[:3], sol.x[3:], tt, k_drag))[1:]
    x0, y0 = (np.floor(q.min(0)) - 60).astype(int)
    x1, y1 = (np.ceil(q.max(0)) + 60).astype(int)
    x0, y0, x1, y1 = max(0, x0), max(0, y0), min(1080, x1), min(1920, y1)
    x1 -= (x1 - x0) % 2
    y1 -= (y1 - y0) % 2
    start = ts[-1] - (gap + 1) / 240
    times = frame_times(video, start, horizon)
    vals = [fr.max(axis=2).astype(np.float32) for fr in stream(video, start, horizon, (x0, y0, x1, y1))]
    n = min(len(times), len(vals))
    added, after, misses, since_fit = [], [], 0, 0
    for i in range(gap, n - gap):
        t = float(times[i])
        if t <= ts[-1] + 1e-6:
            continue
        P = fly(sol.x[:3], sol.x[3:], np.array([0.0, t - t0]), k_drag)[1]
        pu, pv = cam.project(P)[0]
        d = vals[i] - np.maximum(vals[i - gap], vals[i + gap])
        d = cv2.GaussianBlur(d, (0, 0), 1.0)
        cu, cv_ = pu - x0, pv - y0
        r = search + 2 * misses
        ya, yb = int(max(0, cv_ - r)), int(min(d.shape[0], cv_ + r + 1))
        xa, xb = int(max(0, cu - r)), int(min(d.shape[1], cu + r + 1))
        if yb - ya < 3 or xb - xa < 3:
            break
        win = d[ya:yb, xa:xb]
        j = np.unravel_index(int(np.argmax(win)), win.shape)
        peak = float(win[j])
        if peak < thr:
            misses += 1
            if misses > 8:
                break
            continue
        # sub-pixel centroid over the 5x5 around the peak
        yy, xx = ya + j[0], xa + j[1]
        p = d[max(0, yy - 2):yy + 3, max(0, xx - 2):xx + 3]
        w = np.clip(p - peak / 2, 0, None)
        gy, gx = np.mgrid[max(0, yy - 2):yy + 3, max(0, xx - 2):xx + 3]
        u = float((gx * w).sum() / w.sum()) + x0
        v = float((gy * w).sum() / w.sum()) + y0
        err = float(np.hypot(u - pu, v - pv))
        rec = {"t": round(t, 5), "u": round(float(u), 2), "v": round(float(v), 2), "contrast": round(peak, 1),
               "pred_u": round(float(pu), 2), "pred_v": round(float(pv), 2), "err_px": round(err, 2)}
        # the first few points are an extrapolation from the old fit: allow more slack
        if err <= (gate + 3.0 if len(added) < 4 else gate) + 0.5 * misses:
            after.clear()  # a short run of off-path points was clutter, not the bounce
            added.append(rec)
            ts.append(t)
            uv.append([u, v])
            misses = 0
            since_fit += 1
            if since_fit >= 4:
                sol, *_ = fit(cam, np.array(ts), np.array(uv), k_drag)
                since_fit = 0
        else:
            after.append(rec)
            misses += 1
            if len(after) >= 6 or misses > 8:
                break
    return {"added": added, "after": after, "bounce": find_bounce(added, after),
            "roi": [int(x0), int(y0), int(x1), int(y1)]}


def find_bounce(added, after, need=3):
    """The bounce is the lowest point in the picture (largest v) of the fitted
    stretch, if at least `need` off-path points after it climb back up the picture."""
    if not added or len(after) < need:
        return None
    low = max(added[-6:], key=lambda p: p["v"])
    rising = [p for p in after if p["t"] > low["t"]][:need]
    if len(rising) < need or not all(p["v"] < low["v"] - 0.5 for p in rising):
        return None
    if not rising[-1]["v"] < rising[0]["v"]:
        return None
    return {"t": low["t"], "u": low["u"], "v": low["v"]}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--cams", required=True)
    ap.add_argument("--setup", required=True)
    ap.add_argument("--track", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--ball", default="leather", choices=sorted(BALLS))
    ap.add_argument("--thr", type=float, default=10.0)
    args = ap.parse_args()
    cams = json.load(open(args.cams))
    c = cams["cams"][args.setup]
    cam = Camera(c["f_px"], c["rvec"], c["C"])
    track = json.load(open(args.track))
    ext = extend(args.video, track, cam, BALLS[args.ball]["k"], thr=args.thr)
    out = dict(track)
    out["ball"] = track["ball"] + [{"i": None, "t": p["t"], "u": p["u"], "v": p["v"], "diam": None,
                                    "contrast": p["contrast"], "extended": True} for p in ext["added"]]
    out["extension"] = ext
    json.dump(out, open(args.out, "w"), indent=0)
    print(f"added {len(ext['added'])} points, {len(ext['after'])} off-path; bounce {ext['bounce']};",
          "last added t=%s" % (ext["added"][-1]["t"] if ext["added"] else None))
    for p in ext["added"][-3:] + ext["after"][:6]:
        print("  ", p)
    return 0


if __name__ == "__main__":
    sys.exit(main())
