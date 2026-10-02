#!/usr/bin/env python3
"""Calibrate the camera from the painted creases at the bowler's end (the "tap the
stumps" path, done here from rough taps in setups.json).

World frame (metres): origin at the foot of the middle stump at the bowler's end,
+y down the pitch towards the batter, +x to the right as the camera sees it, +z up.

  bowling crease  y = 0          popping crease  y = 1.22
  return creases  x = +/-1.32    stump top       z = 0.711
  (The inner "wide" guidelines are not used: their spacing varies between grounds,
  and on this ground they did not sit at the ICC 0.89 m, so they pulled the fit off
  by 5-9 px.)

1. Each rough line is snapped to the painted line: brightness profiles across the
   line, a sub-pixel peak per profile, then a robust line fit.
2. The camera (focal length f in px, rotation, position) is solved by least squares
   so the projected crease lines and stump land on the snapped image lines. The
   principal point is the image centre. With --shared-f, one focal length is fitted
   across all setups (same phone, same video mode), which is much better conditioned
   than one setup on its own.

Usage:
  python calibrate.py setups.json --frames WORK/look/cal_{t}.jpg --out WORK/cams.json \
      [--shared-f] [--overlay WORK/grid]

Licences: numpy (BSD-3), SciPy (BSD-3), OpenCV (Apache-2.0).
"""
from __future__ import annotations

import argparse
import json
import sys

import cv2
import numpy as np
from scipy.optimize import least_squares

W, H = 1080, 1920
CX, CY = W / 2, H / 2
STUMP_H = 0.711
WORLD_LINES = {  # name -> two world points on the line
    "popping": ((-3, 1.22, 0), (3, 1.22, 0)),
    "bowling": ((-3, 0, 0), (3, 0, 0)),
    "ret_l": ((-1.32, -1.5, 0), (-1.32, 1.22, 0)),
    "ret_r": ((1.32, -1.5, 0), (1.32, 1.22, 0)),
}
R0 = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)  # camera looking down +y, level


def refine_line(gray: np.ndarray, seg, half=22, n=40, lo=0.15, hi=0.85):
    """Snap a rough segment to the white painted line. Returns (pts Nx2, line (p, d))."""
    p0, p1 = np.array(seg[:2], float), np.array(seg[2:], float)
    d = (p1 - p0) / np.linalg.norm(p1 - p0)
    nrm = np.array([-d[1], d[0]])
    offs = np.arange(-half, half + 1, 0.5)
    pts = []
    for s in np.linspace(lo, hi, n):
        c = p0 + s * (p1 - p0)
        xy = c[None, :] + offs[:, None] * nrm[None, :]
        ok = (xy[:, 0] >= 0) & (xy[:, 0] < W - 1) & (xy[:, 1] >= 0) & (xy[:, 1] < H - 1)
        if ok.sum() < len(offs) * 0.8:
            continue
        prof = cv2.remap(gray, xy[:, 0].astype(np.float32).reshape(1, -1),
                         xy[:, 1].astype(np.float32).reshape(1, -1), cv2.INTER_LINEAR).ravel()
        base = np.median(prof)
        k = int(np.argmax(prof))
        if prof[k] - base < 35:  # no bright line here (occluded by a player or a stump)
            continue
        w = np.clip(prof - (base + prof[k]) / 2, 0, None)
        m = np.abs(offs - offs[k]) <= 6
        if w[m].sum() <= 0:
            continue
        o = float((offs[m] * w[m]).sum() / w[m].sum())
        pts.append(c + o * nrm)
    pts = np.array(pts)
    if len(pts) < 6:
        return pts, None
    # robust fit: drop points far from a first fit, then refit
    for _ in range(2):
        vx, vy, x0, y0 = cv2.fitLine(pts.astype(np.float32), cv2.DIST_HUBER, 0, 0.01, 0.01).ravel()
        dist = np.abs((pts[:, 0] - x0) * vy - (pts[:, 1] - y0) * vx)
        keep = dist < max(2.0, 3 * np.median(dist))
        pts = pts[keep]
    vx, vy, x0, y0 = cv2.fitLine(pts.astype(np.float32), cv2.DIST_L2, 0, 0.01, 0.01).ravel()
    return pts, (np.array([x0, y0]), np.array([vx, vy]))


def project(P, f, rvec, C):
    R = cv2.Rodrigues(np.asarray(rvec, float))[0] @ R0
    pc = (np.atleast_2d(P) - C) @ R.T
    return np.stack([f * pc[:, 0] / pc[:, 2] + CX, f * pc[:, 1] / pc[:, 2] + CY], 1), pc[:, 2]


def residuals_setup(f, rvec, C, obs):
    res = []
    for name, (A, B) in WORLD_LINES.items():
        if name not in obs["lines"]:
            continue
        (a, b), _ = project(np.array([A, B], float), f, rvec, C)
        dd = (b - a) / np.linalg.norm(b - a)
        for p in obs["lines"][name]:
            res.append((p[0] - a[0]) * dd[1] - (p[1] - a[1]) * dd[0])
    uv, _ = project(np.array([[0, 0, 0], [0, 0, STUMP_H]], float), f, rvec, C)
    res.extend((uv - np.array([obs["stump_base"], obs["stump_top"]])).ravel() * 0.5)  # taps: half weight
    return np.array(res)


def collect(setup: dict, gray: np.ndarray):
    lines, fitted = {}, {}
    for name in WORLD_LINES:
        pts, ln = refine_line(gray, setup[name])
        if ln is None:
            continue
        # two observations per line: the ends of the snapped stretch, on the fitted line
        p, d = ln
        s = (pts - p) @ d
        lines[name] = [p + s.min() * d, p + s.max() * d]
        fitted[name] = pts
    return {"lines": lines, "stump_base": setup["stump_base"], "stump_top": setup["stump_top"]}, fitted


def solve(obs_list, shared_f=True, f0=1450.0):
    n = len(obs_list)

    def unpack(x):
        if shared_f:
            fs = [x[0]] * n
            rest = x[1:]
        else:
            fs = list(x[:n])
            rest = x[n:]
        poses = [(rest[6 * i:6 * i + 3], rest[6 * i + 3:6 * i + 6]) for i in range(n)]
        return fs, poses

    def fun(x):
        fs, poses = unpack(x)
        return np.concatenate([residuals_setup(fs[i], poses[i][0], poses[i][1], obs_list[i]) for i in range(n)])

    x0 = [f0] if shared_f else [f0] * n
    for _ in range(n):
        x0 += [0.05, 0, 0, 0, -3.0, 1.2]
    sol = least_squares(fun, np.array(x0, float), x_scale="jac")
    J = sol.jac
    dof = max(1, len(sol.fun) - len(sol.x))
    s2 = float(sol.fun @ sol.fun) / dof
    try:
        cov = np.linalg.inv(J.T @ J) * s2
    except np.linalg.LinAlgError:
        cov = np.full((len(sol.x), len(sol.x)), np.nan)
    fs, poses = unpack(sol.x)
    return sol, fs, poses, cov, np.sqrt(s2)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("setups")
    ap.add_argument("--frames", required=True, help="path pattern with {t} for the still of each setup")
    ap.add_argument("--out", required=True)
    ap.add_argument("--shared-f", action="store_true")
    ap.add_argument("--overlay", help="folder for overlay JPGs (for checking by eye; not for the repo)")
    args = ap.parse_args()
    setups = json.load(open(args.setups))["setups"]
    names = list(setups)
    obs_list = []
    for nm in names:
        img = cv2.imread(args.frames.format(t=setups[nm]["frame_t"]))
        gray = cv2.cvtColor(img, cv2.COLOR_BGR2GRAY).astype(np.float32)
        obs, fitted = collect(setups[nm], gray)
        obs_list.append(obs)
        if args.overlay:
            for name, pts in fitted.items():
                for p in pts:
                    cv2.circle(img, (int(p[0]), int(p[1])), 2, (0, 0, 255), -1)
            obs["_img"] = img
    sol, fs, poses, cov, rms = solve(obs_list, args.shared_f)
    n_setups = len(obs_list)
    out = {"rms_px": round(rms, 2), "shared_f": args.shared_f, "cams": {}}
    if args.shared_f:
        out["f_px"] = round(fs[0], 1)
        out["f_sd_px"] = round(float(np.sqrt(cov[0, 0])), 1)
    for i, nm in enumerate(names):
        f, (rv, C) = fs[i], poses[i]
        R = cv2.Rodrigues(np.asarray(rv, float))[0] @ R0
        fwd = R.T @ np.array([0, 0, 1.0])
        i0 = (1 if args.shared_f else n_setups) + 6 * i
        rv_sd = np.sqrt(np.clip(np.diag(cov)[i0:i0 + 3], 0, None))
        out["cams"][nm] = {"f_px": round(float(f), 1), "rvec": [round(float(v), 5) for v in rv],
                           "rvec_sd": [round(float(v), 5) for v in rv_sd],
                           "C": [round(float(v), 3) for v in C],
                           "height_m": round(float(C[2]), 2), "behind_stumps_m": round(float(-C[1]), 2),
                           "tilt_deg": round(float(np.degrees(np.arcsin(fwd[2]))), 1),
                           "lines_found": sorted(obs_list[i]["lines"])}
        if args.overlay:
            img = obs_list[i]["_img"]
            for name, (A, B) in WORLD_LINES.items():
                (a, b), _ = project(np.array([A, B], float), f, rv, C)
                cv2.line(img, tuple(int(v) for v in a), tuple(int(v) for v in b), (0, 255, 0), 1, cv2.LINE_AA)
            # far end check: far stumps base and top, far popping crease
            far, _ = project(np.array([[0, 20.12, 0], [0, 20.12, STUMP_H], [-1.32, 18.9, 0], [1.32, 18.9, 0]]),
                             f, rv, C)
            cv2.line(img, tuple(int(v) for v in far[0]), tuple(int(v) for v in far[1]), (0, 255, 255), 1)
            cv2.line(img, tuple(int(v) for v in far[2]), tuple(int(v) for v in far[3]), (0, 255, 255), 1)
            cv2.imwrite(f"{args.overlay}/calib_{nm}.jpg", img)
    json.dump(out, open(args.out, "w"), indent=1)
    print(json.dumps(out, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
