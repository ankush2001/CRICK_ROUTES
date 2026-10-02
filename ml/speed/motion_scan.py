#!/usr/bin/env python3
"""Pass 1: find deliveries in a long net-session clip from motion alone.

Streams the video through ffmpeg as small greyscale frames (nothing is written
to disk), keeps every Nth frame, and records for each kept frame:

  shift    global image shift against the previous kept frame, in pixels, from
           phase correlation (the camera was moved, panned or bumped)
  bands    share of pixels that changed by more than --delta grey levels, in
           horizontal bands of the image (portrait video: the far end of the
           pitch is near the top, the near end near the bottom). A plain mean
           difference is useless here: at night, 240 fps footage is so noisy that
           the mean difference of a still scene is 10-14 grey levels.

The output is a small .npz time series in the work folder. `find_deliveries.py`
turns it into candidate deliveries.

Usage:
  python motion_scan.py VIDEO --out WORK/scan.npz [--every 4] [--width 270]

Licence notes: uses numpy (BSD-3), OpenCV (Apache-2.0) and the ffmpeg binary as an external tool.
"""
from __future__ import annotations

import argparse
import json
import subprocess
import sys

import cv2
import numpy as np


def probe(video: str) -> dict:
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-select_streams", "v:0",
         "-show_entries", "stream=width,height,avg_frame_rate,nb_frames:stream_side_data=rotation",
         "-of", "json", video],
        check=True, capture_output=True, text=True).stdout
    s = json.loads(out)["streams"][0]
    num, den = (int(x) for x in s["avg_frame_rate"].split("/"))
    rot = 0
    for sd in s.get("side_data_list", []):
        if "rotation" in sd:
            rot = int(sd["rotation"])
    w, h = s["width"], s["height"]
    if abs(rot) == 90:
        w, h = h, w
    return {"width": w, "height": h, "fps": num / den, "frames": int(s.get("nb_frames", 0)), "rotation": rot}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("video")
    ap.add_argument("--out", required=True)
    ap.add_argument("--every", type=int, default=4, help="keep every Nth frame (4 at 240 fps = 60 fps)")
    ap.add_argument("--width", type=int, default=270, help="downscaled width (display orientation)")
    ap.add_argument("--bands", type=int, default=16)
    ap.add_argument("--delta", type=int, default=30)
    ap.add_argument("--start", type=float, default=0.0)
    ap.add_argument("--dur", type=float, default=0.0, help="0 = to the end")
    args = ap.parse_args()

    info = probe(args.video)
    w = args.width
    h = int(round(info["height"] * w / info["width"] / 2) * 2)
    # Hardware decode + scale on the GPU (VideoToolbox); about 280 decoded frames a
    # second on an M-series Mac, so a 4.7-minute 240 fps clip takes about 4 minutes.
    vf = (f"scale_vt={w}:{h},hwdownload,format=nv12,format=gray,"
          f"select='not(mod(n\\,{args.every}))'")
    cmd = ["ffmpeg", "-v", "error", "-hwaccel", "videotoolbox",
           "-hwaccel_output_format", "videotoolbox_vld", "-ss", str(args.start),
           *(["-t", str(args.dur)] if args.dur else []), "-i", args.video,
           "-vf", vf, "-fps_mode", "passthrough", "-f", "rawvideo", "-"]
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE)
    size = w * h
    prev = None
    glob, bands, idx = [], [], []
    n = 0
    edges = np.linspace(0, h, args.bands + 1).astype(int)
    while True:
        buf = proc.stdout.read(size)
        if len(buf) < size:
            break
        img = np.frombuffer(buf, np.uint8).reshape(h, w)
        f = cv2.GaussianBlur(img, (5, 5), 0).astype(np.float32)
        if prev is not None:
            (dx, dy), _ = cv2.phaseCorrelate(prev, f)
            moved = np.abs(f - prev) > args.delta
            glob.append(float(np.hypot(dx, dy)))
            bands.append([float(moved[edges[i]:edges[i + 1]].mean()) for i in range(args.bands)])
            idx.append(n * args.every)
        prev = f
        n += 1
        if n % 2000 == 0:
            print(f"  {n * args.every} frames", file=sys.stderr)
    proc.wait()
    frame = np.array(idx)
    np.savez_compressed(args.out, frame=frame, t=args.start + frame / info["fps"], shift=np.array(glob),
                        bands=np.array(bands), fps=info["fps"], width=w, height=h, every=args.every)
    print(json.dumps({**info, "kept": n, "scan": args.out}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
