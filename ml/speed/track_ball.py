#!/usr/bin/env python3
"""Pass 3: detect and track the ball through one delivery (classical CV, no model).

Frames are streamed from ffmpeg straight into memory (nothing written to disk).
For each frame:

1. Brighter-than-both-neighbours difference. For frame t and a gap k,
   D = V(t) - max(V(t-k), V(t+k)), with V the HSV "value" (max of R, G, B).
   A white ball that is in frame t but has moved on in t-k and t+k is bright in
   D. Dark moving things (trousers, shadows) come out negative; still things
   cancel; sensor noise mostly stays under the threshold.
2. Colour and shape filter. Keep blobs that are near-white in the frame itself
   (high value, low saturation), roughly round (not long and thin), with a
   contrast of at least 40 grey levels.
3. Size. The ball's diameter is measured on the half-maximum region of D around
   the blob as the *minor axis* of its second moments (4 * sqrt(smallest
   eigenvalue)), so blur along the direction of travel does not inflate it.
4. Tracking. Greedy track building with a constant-velocity prediction and a gate
   that grows with speed (a "Kalman-lite"). Among tracks of 15+ frames that move
   at least 60 px, the ball is the one that shrinks (it flies away from a
   camera behind the bowler) and lasts longest.

Output JSON: every tracked point (frame index, presentation time, u, v,
diameter_px, contrast) in full-frame pixel coordinates (display orientation).

Usage:
  python track_ball.py VIDEO --start 99.0 --dur 2.0 --out WORK/d1.json \
      [--roi 0,550,1080,1200]

Licences: numpy (BSD-3), OpenCV (Apache-2.0), ffmpeg (LGPL, external binary).
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
from collections import deque

import cv2
import numpy as np


def frame_times(video: str, start: float, dur: float) -> np.ndarray:
    """Presentation times of the frames ffmpeg outputs for -ss start -t dur."""
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "v:0", "-read_intervals",
         f"{max(0, start - 2)}%{start + dur + 2}", "-show_entries", "packet=pts_time",
         "-of", "csv=p=0", video], check=True, capture_output=True, text=True).stdout
    ts = np.array(sorted(float(x.strip(",")) for x in out.split() if x.strip(",")))
    return ts[(ts >= start - 1e-6) & (ts < start + dur - 1e-6)]


def stream(video: str, start: float, dur: float, roi):
    x0, y0, x1, y1 = roi
    w, h = x1 - x0, y1 - y0
    cmd = ["ffmpeg", "-v", "error", "-hwaccel", "videotoolbox", "-ss", f"{start}", "-t", f"{dur}",
           "-i", video, "-vf", f"crop={w}:{h}:{x0}:{y0}", "-fps_mode", "passthrough",
           "-pix_fmt", "bgr24", "-f", "rawvideo", "-"]
    p = subprocess.Popen(cmd, stdout=subprocess.PIPE)
    size = w * h * 3
    while True:
        buf = p.stdout.read(size)
        if len(buf) < size:
            break
        yield np.frombuffer(buf, np.uint8).reshape(h, w, 3)
    p.wait()


def minor_diameter(dpatch: np.ndarray) -> float:
    """4*sqrt(smallest second-moment eigenvalue) of the half-max region."""
    peak = float(dpatch.max())
    m = dpatch >= 0.5 * peak
    ys, xs = np.nonzero(m)
    if len(xs) < 3:
        return float(max(1, len(xs)))
    c = np.cov(np.vstack([xs, ys]).astype(float)) + np.eye(2) * (1 / 12)  # pixel quantisation
    lam = np.linalg.eigvalsh(c)
    return float(4 * np.sqrt(max(lam[0], 1e-3)))


def detect_frame(v_prev, v_cur, v_next, sat_cur, thr=30, min_area=4, max_area=1500):
    d = v_cur - np.maximum(v_prev, v_next)
    mask = ((d > thr) & (v_cur > 120) & (sat_cur < 90)).astype(np.uint8)
    mask = cv2.morphologyEx(mask, cv2.MORPH_OPEN, np.ones((2, 2), np.uint8))
    n, lab, stats, cents = cv2.connectedComponentsWithStats(mask, 8)
    out = []
    for j in range(1, n):
        x, y, w, h, area = stats[j]
        if not (min_area <= area <= max_area):
            continue
        if max(w, h) > 4 * max(1, min(w, h)) or area / float(w * h) < 0.35:
            continue  # long thin or ragged: bat edges, crease lines, arms, clothing
        contrast = float(d[y:y + h, x:x + w][lab[y:y + h, x:x + w] == j].mean())
        if contrast < 40:
            continue
        pad = 3
        ya, yb = max(0, y - pad), min(d.shape[0], y + h + pad)
        xa, xb = max(0, x - pad), min(d.shape[1], x + w + pad)
        out.append({"u": float(cents[j][0]), "v": float(cents[j][1]), "area": int(area),
                    "diam": round(minor_diameter(np.clip(d[ya:yb, xa:xb], 0, None).astype(float)), 2),
                    "contrast": round(contrast, 1)})
    return out


def detect(video, start, dur, roi, k=3, thr=30):
    buf = deque(maxlen=2 * k + 1)
    dets = [[] for _ in range(k)]
    for fr in stream(video, start, dur, roi):
        v = fr.max(axis=2).astype(np.int16)
        s = v - fr.min(axis=2)
        buf.append((v, s))
        if len(buf) == 2 * k + 1:
            dets.append(detect_frame(buf[0][0], buf[k][0], buf[-1][0], buf[k][1], thr))
    dets.extend([[] for _ in range(k)])
    return dets


def build_tracks(dets, max_gap=3, min_len=15):
    tracks, used = [], set()
    for i0 in range(len(dets)):
        for j0 in range(len(dets[i0])):
            if (i0, j0) in used:
                continue
            tr, gap, i = [(i0, j0)], 0, i0
            while i + 1 < len(dets) and gap <= max_gap:
                i += 1
                (fa, ja) = tr[-1]
                ua, va = dets[fa][ja]["u"], dets[fa][ja]["v"]
                if len(tr) >= 2:
                    fb, jb = tr[-2]
                    vu = (ua - dets[fb][jb]["u"]) / (fa - fb)
                    vv = (va - dets[fb][jb]["v"]) / (fa - fb)
                    dt = i - fa
                    pu, pv, gate = ua + vu * dt, va + vv * dt, 5 + 0.5 * np.hypot(vu, vv) * dt
                else:
                    pu, pv, gate = ua, va, 40.0
                best, bd = None, gate
                for j, dd in enumerate(dets[i]):
                    dist = np.hypot(dd["u"] - pu, dd["v"] - pv)
                    if dist < bd and (i, j) not in used:
                        best, bd = j, dist
                if best is None:
                    gap += 1
                    continue
                gap = 0
                tr.append((i, best))
            if len(tr) >= min_len:
                us = [dets[a][b]["u"] for a, b in tr]
                vs = [dets[a][b]["v"] for a, b in tr]
                if np.hypot(us[-1] - us[0], vs[-1] - vs[0]) > 60:
                    tracks.append(tr)
                    used.update(tr)
    return tracks


def score(tr, dets):
    ds = np.array([dets[a][b]["diam"] for a, b in tr])
    n = len(ds)
    first = np.median(ds[: n // 3])
    shrink = first / max(np.median(ds[-(n // 3):]), 0.5)
    if shrink <= 1.3:
        return 0.0
    # Just after release the ball is 3-5 m from the lens: 10-25 px across. A small
    # shrinking blob is usually a shoe or a fielder far away, so weight it down.
    near = 1.0 if first >= 9 else 0.2
    return n * min(shrink, 3.0) * near


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--start", type=float, required=True)
    ap.add_argument("--dur", type=float, default=2.0)
    ap.add_argument("--roi", default="0,550,1080,1200",
                    help="search region x0,y0,x1,y1 (full-frame px). Leaving out the bottom of "
                         "the frame keeps the bowler's white shoes out of the search")
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    roi = tuple(int(x) for x in args.roi.split(","))
    ts = frame_times(args.video, args.start, args.dur)
    dets = detect(args.video, args.start, args.dur, roi)
    n = min(len(ts), len(dets))
    ts, dets = ts[:n], dets[:n]
    tracks = sorted(build_tracks(dets), key=lambda tr: score(tr, dets), reverse=True)
    res = {"video_start": args.start, "roi": roi, "frames": n,
           "detections_per_frame": round(float(np.mean([len(d) for d in dets])), 2),
           "n_tracks": len(tracks), "ball": None}
    if tracks and score(tracks[0], dets) > 0:
        res["ball"] = [{"i": a, "t": round(float(ts[a]), 5),
                        "u": round(dets[a][b]["u"] + roi[0], 2), "v": round(dets[a][b]["v"] + roi[1], 2),
                        "diam": dets[a][b]["diam"], "contrast": dets[a][b]["contrast"]}
                       for a, b in tracks[0]]
    json.dump(res, open(args.out, "w"), indent=0)
    b = res["ball"]
    print(json.dumps({k: v for k, v in res.items() if k != "ball"}),
          "ball:", "none" if not b else f"{len(b)} frames {b[0]['t']:.3f}-{b[-1]['t']:.3f}s "
          f"diam {b[0]['diam']:.1f}->{b[-1]['diam']:.1f}px")
    return 0


if __name__ == "__main__":
    sys.exit(main())
