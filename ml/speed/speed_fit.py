#!/usr/bin/env python3
"""Pass 4: ball speed from one camera behind the bowler.

Why this works from behind the bowler at all: the ball flies almost straight away
from the lens, so its image position alone says very little about how far it has
gone. Two things pin the depth down:

  * the calibrated camera (calibrate.py): every tracked pixel becomes a ray in
    metres, in a frame where "down" is known (the pitch is the ground plane);
  * physics: between release and bounce the ball only feels gravity (9.81 m/s^2,
    known) and air drag (small, modelled). Gravity bends the image path by an
    amount that depends on how far away the ball is, so the path's curvature and
    its slowing-down in the picture (perspective) fix the depth and the speed.

The fit: unknown release state (position P0, velocity V0, 6 numbers), integrate
the flight with gravity + drag, project every frame through the camera, and
minimise the pixel error against the tracked ball (robust loss). When
extend_track.py found the bounce, the fit also requires the ball to touch the
pitch at that moment, which is a strong depth anchor (the bounce point is on the
calibrated ground plane). The ball's size in pixels is NOT used in the fit; it
gives the independent cross-check `check_size_to_bounce`.

Uncertainty (reported as a range, not a single number), half-width =
  sqrt((1.96 fit_sd)^2 + (1.96 calibration_sd)^2 + ball_type^2 + track_start^2)
  * fit_sd: from the Jacobian and the robust pixel noise;
  * calibration_sd: focal length and each rotation axis moved by one standard
    error from calibrate.py (camera position only translates the world: no effect);
  * ball_type: leather (k = 0.0070 /m) vs tennis ball (k = 0.020 /m) drag;
  * track_start: refit without the first 5 frames (hand and arm blur near release);
  * bounce_time: the bounce moved one frame either way.

Usage:
  python speed_fit.py --cams WORK/cams.json --setup d2 --track WORK/d2_x.json [--ball leather]

Licences: numpy (BSD-3), SciPy (BSD-3), OpenCV (Apache-2.0).
"""
from __future__ import annotations

import argparse
import json
import sys

import cv2
import numpy as np
from scipy.optimize import least_squares

from calibrate import CX, CY, R0

G = 9.81
BALLS = {  # drag constant k = rho * Cd * A / (2 m), diameter D
    "leather": {"k": 1.2 * 0.45 * 0.004015 / (2 * 0.156), "D": 0.0715},
    "tennis": {"k": 1.2 * 0.55 * 0.003526 / (2 * 0.057), "D": 0.067},
}


class Camera:
    def __init__(self, f, rvec, C):
        self.f = float(f)
        self.R = cv2.Rodrigues(np.asarray(rvec, float))[0] @ R0
        self.C = np.asarray(C, float)

    def project(self, P):
        pc = (np.atleast_2d(P) - self.C) @ self.R.T
        return np.stack([self.f * pc[:, 0] / pc[:, 2] + CX, self.f * pc[:, 1] / pc[:, 2] + CY], 1)

    def ray(self, u, v):
        d = self.R.T @ np.array([(u - CX) / self.f, (v - CY) / self.f, 1.0])
        return d / np.linalg.norm(d)


def fly(P0, V0, ts, k, sub=1, az=-G):
    """Positions at times ts (ts[0] = 0, increasing) under a constant vertical
    acceleration az (gravity, minus any spin lift) + quadratic drag (RK4)."""
    out = np.empty((len(ts), 3))
    p, v = np.array(P0, float), np.array(V0, float)
    out[0] = p
    g = np.array([0, 0, az])

    def acc(vv):
        return g - k * np.linalg.norm(vv) * vv

    for i in range(1, len(ts)):
        h = (ts[i] - ts[i - 1]) / sub
        for _ in range(sub):
            k1v = acc(v); k1p = v
            k2v = acc(v + 0.5 * h * k1v); k2p = v + 0.5 * h * k1v
            k3v = acc(v + 0.5 * h * k2v); k3p = v + 0.5 * h * k2v
            k4v = acc(v + h * k3v); k4p = v + h * k3v
            p = p + h / 6 * (k1p + 2 * k2p + 2 * k3p + k4p)
            v = v + h / 6 * (k1v + 2 * k2v + 2 * k3v + k4v)
        out[i] = p
    return out


BALL_R = 0.036  # the ball's centre is one radius above the pitch when it bounces


def fit(cam: Camera, ts, uv, k, bounce=None, bounce_sd=0.02):
    """Fit the flight to the image track.

    Without a bounce: 6 unknowns (release position and velocity) and the vertical
    acceleration is gravity. That is biased: a seam-up ball with backspin gets
    Magnus lift (often 10-25 % of g), so "gravity as a ruler" overestimates the
    distance and the speed.

    With a bounce (t, u, v): the bounce pixel on the calibrated pitch fixes the
    ball's 3-D position at that moment, so the vertical acceleration is left free
    (7 unknowns) and comes out of the fit; it should land between about -12 m/s^2
    (topspin dip) and -7 m/s^2 (strong backspin lift).
    """
    ts = np.asarray(ts, float)
    uv = np.asarray(uv, float)
    t0 = ts[0]
    rel = ts - t0
    free_az = bounce is not None
    P0 = cam.C + cam.ray(*uv[0]) * 4.5
    x0 = np.concatenate([P0, [0.0, 30.0, -1.0]] + ([[-G]] if free_az else []))
    tb = None if bounce is None else bounce[0] - t0

    def fun(x):
        az = x[6] if free_az else -G
        r = (cam.project(fly(x[:3], x[3:6], rel, k, az=az)) - uv).ravel()
        if tb is not None:
            zb = fly(x[:3], x[3:6], np.array([0.0, tb]), k, az=az)[1, 2]
            r = np.append(r, (zb - BALL_R) / bounce_sd)
        return r

    scale = [1, 1, 1, 10, 10, 10] + ([3] if free_az else [])
    # robust first pass, drop gross outliers, then a plain least-squares pass so the
    # bounce constraint is not down-weighted by the robust loss
    sol = least_squares(fun, x0, loss="soft_l1", f_scale=1.5, x_scale=scale)
    pix = sol.fun[: 2 * len(rel)].reshape(-1, 2)
    sig = max(float(np.median(np.abs(pix)) / 0.6745), 0.5)
    keep = np.hypot(pix[:, 0], pix[:, 1]) < 4 * sig
    if keep.sum() < len(keep):
        return fit(cam, ts[keep], uv[keep], k, bounce, bounce_sd)
    sol = least_squares(fun, sol.x, x_scale=scale)
    J = sol.jac
    res = sol.fun[: 2 * len(rel)]
    s2 = max(float(np.sum(res ** 2) / max(1, len(res) - len(sol.x))), 0.25)  # pixel noise, floor 0.5 px
    w = np.ones(len(sol.fun))
    w[: 2 * len(rel)] = 1 / s2
    cov = np.linalg.pinv(J.T @ (J * w[:, None]))
    V = sol.x[3:6]
    sp = float(np.linalg.norm(V))
    gsp = V / sp
    sd_speed = float(np.sqrt(max(gsp @ cov[3:6, 3:6] @ gsp, 0)))
    return sol, sp, sd_speed, float(np.sqrt(np.mean(res ** 2)))


def ground_point(cam: Camera, u, v, z=BALL_R):
    d = cam.ray(u, v)
    s = (z - cam.C[2]) / d[2]
    return cam.C + s * d


def analyse(cam_json: dict, setup: str, track: dict, ball: str = "leather", use_bounce=True):
    c = cam_json["cams"][setup]
    b = track["ball"]
    ts = np.array([p["t"] for p in b])
    uv = np.array([[p["u"], p["v"]] for p in b])
    diam = np.array([p["diam"] if p.get("diam") else np.nan for p in b], float)
    bounce = (track.get("extension") or {}).get("bounce") if use_bounce else None
    bnc = None if not bounce else (bounce["t"], bounce["u"], bounce["v"])
    if bnc is not None:  # only the flight before the bounce
        pre = ts <= bnc[0] + 1e-6
        ts, uv, diam = ts[pre], uv[pre], diam[pre]
    k = BALLS[ball]["k"]
    f_sd = cam_json.get("f_sd_px", 15.0)
    rv_sd = c.get("rvec_sd", [0.005] * 3)

    def run(f=None, rvec=None, kk=k, skip=0, b=bnc):
        cam = Camera(f or c["f_px"], c["rvec"] if rvec is None else rvec, c["C"])
        return cam, fit(cam, ts[skip:], uv[skip:], kk, b)

    cam, (sol, sp, sd, rms) = run()
    rel = ts - ts[0]
    P0, V0 = sol.x[:3], sol.x[3:6]
    path = fly(P0, V0, rel, k, az=sol.x[6] if bnc is not None else -G)
    # calibration: one standard error on the focal length and on each rotation axis
    calib = [run(f=c["f_px"] + f_sd)[1][1] - sp]
    for j in range(3):
        rv = np.array(c["rvec"], float)
        rv[j] += rv_sd[j]
        calib.append(run(rvec=rv)[1][1] - sp)
    calib_sd = float(np.sqrt(np.sum(np.square(calib))))
    ball_shift = run(kk=BALLS["tennis" if ball == "leather" else "leather"]["k"])[1][1] - sp
    # dropping the first 5 frames: the speed is then read 5 frames later, after drag has
    # taken about k v^2 dt off it, so add that back to compare like with like
    skip_shift = run(skip=5)[1][1] + k * sp * sp * (ts[5] - ts[0]) - sp
    bounce_shift = 0.0
    if bnc is not None:  # the true bounce can fall up to one frame either side
        bounce_shift = max(abs(run(b=(bnc[0] + s_ * 1 / 240, bnc[1], bnc[2]))[1][1] - sp) for s_ in (-1, 1))
    half = float(np.sqrt((1.96 * sd) ** 2 + (1.96 * calib_sd) ** 2 + ball_shift ** 2 + skip_shift ** 2
                         + bounce_shift ** 2))
    out = {
        "frames": int(len(ts)), "t_first": round(float(ts[0]), 4), "t_last": round(float(ts[-1]), 4),
        "bounce_used": bnc is not None,
        "speed_kmh": round(sp * 3.6, 1),
        "range_kmh": [round((sp - half) * 3.6, 1), round((sp + half) * 3.6, 1)],
        "half_width_kmh": round(half * 3.6, 1),
        "budget_kmh": {"fit_sd": round(sd * 3.6, 2), "calibration_sd": round(calib_sd * 3.6, 2),
                       "ball_type": round(ball_shift * 3.6, 2), "track_start": round(float(skip_shift) * 3.6, 2),
                       "bounce_time": round(bounce_shift * 3.6, 2)},
        "vertical_accel_ms2": round(float(sol.x[6]), 2) if bnc is not None else -G,
        "rms_px": round(rms, 2),
        "first_point_m": [round(float(v), 2) for v in P0],
        "last_point_m": [round(float(v), 2) for v in path[-1]],
        "velocity_ms": [round(float(v), 2) for v in V0],
    }
    # Independent cross-check, no physics fit: start point from the ball's size in
    # pixels (range = f D / diameter), end point = the bounce on the calibrated pitch.
    first = np.isfinite(diam[:8])
    if bnc is not None and first.sum() >= 4:
        d0 = float(np.median(diam[:8][first]))
        t_d0 = float(np.median(ts[:8][first]))
        u0, v0 = np.median(uv[:8][first], axis=0)
        P_start = cam.C + cam.ray(u0, v0) * (cam.f * BALLS[ball]["D"] / d0)
        P_b = ground_point(cam, bnc[1], bnc[2])
        dt = bnc[0] - t_d0
        v_avg = float(np.linalg.norm(P_b - P_start) / dt)
        v_start = v_avg + k * v_avg * v_avg * dt / 2  # back to the speed at the start point
        out["check_size_to_bounce"] = {"start_m": [round(float(x), 2) for x in P_start],
                                       "bounce_m": [round(float(x), 2) for x in P_b],
                                       "speed_kmh": round(v_start * 3.6, 1)}
        out["bounce_m"] = [round(float(x), 2) for x in P_b]
        out["bounce_from_batter_stumps_m"] = round(20.12 - float(P_b[1]), 1)
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--cams", required=True)
    ap.add_argument("--setup", required=True)
    ap.add_argument("--track", required=True)
    ap.add_argument("--ball", default="leather", choices=sorted(BALLS))
    ap.add_argument("--no-bounce", action="store_true", help="ignore the bounce constraint")
    args = ap.parse_args()
    r = analyse(json.load(open(args.cams)), args.setup, json.load(open(args.track)), args.ball, not args.no_bounce)
    print(json.dumps(r, indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
