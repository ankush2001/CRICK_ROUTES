#!/usr/bin/env python3
"""Draw one delivery's ball track, fitted flight and bounce on a small, privacy-safe JPG.

  python render_samples.py VIDEO --cams WORK/cams.json --setup d2 --track WORK/d2_x.json \
      --out ml/speed/samples/d2.jpg [--scale 0.5] [--crop 0,500,1080,1750]

Privacy: the background frame is blurred all over (Gaussian, sigma 12 px at full
resolution) before anything is drawn, so faces, names and numbers on shirts can't
be read; then the image is downscaled. Only the overlay is sharp: the calibrated
creases (green), the tracked ball (dots, magenta at release to yellow at the
bounce), the fitted flight (white line) and the bounce (red ring). Check every
sample by eye before committing it.
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys

import cv2
import numpy as np

from calibrate import STUMP_H, WORLD_LINES
from speed_fit import BALLS, G, Camera, analyse, fly


def grab(video: str, t: float) -> np.ndarray:
    raw = subprocess.run(["ffmpeg", "-v", "error", "-ss", f"{t}", "-i", video, "-frames:v", "1",
                          "-f", "rawvideo", "-pix_fmt", "bgr24", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.uint8).reshape(1920, 1080, 3).copy()


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--cams", required=True)
    ap.add_argument("--setup", required=True)
    ap.add_argument("--track", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--scale", type=float, default=0.5)
    ap.add_argument("--crop", default="0,500,1080,1750")
    ap.add_argument("--ball", default="leather", choices=sorted(BALLS))
    args = ap.parse_args()

    cams = json.load(open(args.cams))
    c = cams["cams"][args.setup]
    cam = Camera(c["f_px"], c["rvec"], c["C"])
    track = json.load(open(args.track))
    res = analyse(cams, args.setup, track, args.ball)
    ball = track["ball"]
    bounce = (track.get("extension") or {}).get("bounce")
    t_bg = (bounce or ball[-1])["t"] + 0.15  # ball gone, bowler mostly past
    img = cv2.GaussianBlur(grab(args.video, t_bg), (0, 0), 12)

    for A, B in WORLD_LINES.values():
        (a, b) = cam.project(np.array([A, B], float))
        cv2.line(img, tuple(int(v) for v in a), tuple(int(v) for v in b), (90, 220, 90), 2, cv2.LINE_AA)
    far = cam.project(np.array([[-1.32, 18.9, 0], [1.32, 18.9, 0], [0, 20.12, 0], [0, 20.12, STUMP_H]]))
    cv2.line(img, tuple(int(v) for v in far[0]), tuple(int(v) for v in far[1]), (90, 220, 90), 1, cv2.LINE_AA)
    cv2.line(img, tuple(int(v) for v in far[2]), tuple(int(v) for v in far[3]), (90, 220, 90), 2, cv2.LINE_AA)

    # fitted flight, from the first tracked point to the bounce (or the last point)
    P0 = np.array(res["first_point_m"])
    V0 = np.array(res["velocity_ms"])
    az = res["vertical_accel_ms2"] if res["bounce_used"] else -G
    t_end = (bounce["t"] if bounce else ball[-1]["t"]) - res["t_first"]
    tt = np.linspace(0, t_end, 80)
    q = cam.project(fly(P0, V0, tt, BALLS[args.ball]["k"], az=az)).astype(np.int32)
    cv2.polylines(img, [q], False, (255, 255, 255), 1, cv2.LINE_AA)

    t0, t1 = ball[0]["t"], ball[-1]["t"]
    for p in ball:
        if bounce and p["t"] > bounce["t"]:
            continue
        s = (p["t"] - t0) / max(t1 - t0, 1e-3)
        cv2.circle(img, (int(round(p["u"])), int(round(p["v"]))), 3,
                   (int(255 * (1 - s)), int(60 + 195 * s), 255), -1, cv2.LINE_AA)
    if bounce:
        cv2.circle(img, (int(round(bounce["u"])), int(round(bounce["v"]))), 12, (40, 40, 255), 2, cv2.LINE_AA)

    x0, y0, x1, y1 = (int(v) for v in args.crop.split(","))
    img = cv2.resize(img[y0:y1, x0:x1], None, fx=args.scale, fy=args.scale, interpolation=cv2.INTER_AREA)
    lo, hi = res["range_kmh"]
    lines = [f"{args.setup}  t={res['t_first']:.2f}s  {res['frames']} frames",
             (f"{lo:.0f}-{hi:.0f} km/h (95%), bounce-anchored" if res["bounce_used"]
              else "no bounce found: not measurable")]
    for i, text in enumerate(lines):
        y = 20 + 20 * i
        cv2.putText(img, text, (8, y), cv2.FONT_HERSHEY_SIMPLEX, 0.5, (0, 0, 0), 3, cv2.LINE_AA)
        cv2.putText(img, text, (8, y), cv2.FONT_HERSHEY_SIMPLEX, 0.5, (255, 255, 255), 1, cv2.LINE_AA)
    cv2.imwrite(args.out, img, [cv2.IMWRITE_JPEG_QUALITY, 70])
    return 0


if __name__ == "__main__":
    sys.exit(main())
