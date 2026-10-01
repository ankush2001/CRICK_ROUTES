#!/usr/bin/env python3
"""Unit tests for the ball-speed prototype, on synthetic data only (no video needed).

  python -m unittest test_speed.py -v      (from ml/speed, with numpy, scipy, opencv)
"""
from __future__ import annotations

import unittest

import cv2
import numpy as np

import calibrate as cal
import find_deliveries
from extend_track import find_bounce
from speed_fit import BALL_R, BALLS, G, Camera, fit, fly

K = BALLS["leather"]["k"]
TRUE_RVEC = [0.04, 0.01, -0.005]  # about 2.3 deg up, small yaw and roll
TRUE_C = np.array([0.05, -3.4, 1.45])
TRUE_F = 1282.0


def synthetic_still(f=TRUE_F, rvec=TRUE_RVEC, C=TRUE_C):
    """Grey pitch with white crease lines and a dark stump, as the phone would see them."""
    img = np.full((cal.H, cal.W), 110, np.uint8)
    for A, B in cal.WORLD_LINES.values():
        A, B = np.array(A, float), np.array(B, float)
        pts = A + np.linspace(0, 1, 200)[:, None] * (B - A)
        uv, z = cal.project(pts, f, rvec, C)
        uv = uv[z > 0.2]
        cv2.polylines(img, [np.round(uv * 16).astype(np.int32)], False, 235, 8, cv2.LINE_AA, shift=4)
    return img.astype(np.float32)


def rough_taps(f=TRUE_F, rvec=TRUE_RVEC, C=TRUE_C, err=6.0, seed=1):
    """What a person tapping the lines might give: true positions plus a few px of error."""
    rng = np.random.default_rng(seed)
    setup = {}
    spans = {"popping": ((-1.9, 1.22, 0), (1.9, 1.22, 0)), "bowling": ((-1.9, 0, 0), (1.9, 0, 0)),
             "ret_l": ((-1.32, 1.22, 0), (-1.32, -0.6, 0)), "ret_r": ((1.32, 1.22, 0), (1.32, -0.6, 0))}
    for name, (A, B) in spans.items():
        uv, _ = cal.project(np.array([A, B], float), f, rvec, C)
        setup[name] = list((uv + rng.normal(0, err, uv.shape)).ravel())
    uv, _ = cal.project(np.array([[0, 0, 0], [0, 0, cal.STUMP_H]], float), f, rvec, C)
    setup["stump_base"], setup["stump_top"] = list(uv[0]), list(uv[1])
    return setup


class CalibrationTests(unittest.TestCase):
    def test_line_snaps_to_painted_line(self):
        img = synthetic_still()
        setup = rough_taps(err=0)
        obs, _ = cal.collect(rough_taps(err=8), img)
        for name in ("popping", "bowling"):
            (a, b) = obs["lines"][name]
            x0, y0, x1, y1 = setup[name]
            # distance of the snapped end points from the true line
            d = np.array([x1 - x0, y1 - y0]) / np.hypot(x1 - x0, y1 - y0)
            for p in (a, b):
                self.assertLess(abs((p[0] - x0) * d[1] - (p[1] - y0) * d[0]), 1.5, name)  # within 1.5 px of an 8 px wide line

    def test_recovers_focal_length_and_camera(self):
        stills = [(synthetic_still(rvec=rv), rough_taps(rvec=rv, seed=i))
                  for i, rv in enumerate([TRUE_RVEC, [0.08, 0.0, 0.0], [-0.02, 0.02, 0.01]])]
        obs = [cal.collect(s, img)[0] for img, s in stills]
        sol, fs, poses, cov, rms = cal.solve(obs, shared_f=True)
        self.assertLess(abs(fs[0] - TRUE_F) / TRUE_F, 0.02)
        for _rv, C in poses:
            self.assertLess(np.linalg.norm(np.asarray(C) - TRUE_C), 0.10)
        self.assertLess(rms, 1.5)


def synthetic_delivery(speed_kmh=110.0, az=-8.0, noise=0.3, seed=0):
    """A ball released 2.1 m up near the popping crease, angled in towards the stumps,
    with spin lift (az above -g). Returns camera, times, pixels, bounce (t, u, v)."""
    cam = Camera(TRUE_F, TRUE_RVEC, TRUE_C)
    v = speed_kmh / 3.6
    P0 = np.array([-0.9, 1.3, 2.1])
    d = np.array([0.06, 1.0, -0.075])
    V0 = v * d / np.linalg.norm(d)
    tt = np.arange(0, 0.8, 1 / 240)
    path = fly(P0, V0, tt, K, az=az)
    nb = int(np.argmax(path[:, 2] < BALL_R))  # first frame at or below bounce height
    ts = tt[:nb]
    rng = np.random.default_rng(seed)
    uv = cam.project(path[:nb]) + rng.normal(0, noise, (nb, 2))
    # the frame closest to the bounce plays the "lowest point in the picture"
    tb = tt[nb - 1]
    return cam, ts, uv, (tb, uv[-1, 0], uv[-1, 1]), v


class SpeedFitTests(unittest.TestCase):
    def test_bounce_anchored_fit_recovers_speed_and_lift(self):
        cam, ts, uv, bounce, v = synthetic_delivery(az=-8.0)
        sol, sp, sd, rms = fit(cam, ts, uv, K, bounce)
        self.assertLess(abs(sp - v) * 3.6, 2.0, f"fitted {sp * 3.6:.1f} km/h, true {v * 3.6:.1f}")
        self.assertLess(abs(sol.x[6] - -8.0), 1.0)
        self.assertLess(rms, 0.6)

    def test_gravity_only_fit_is_biased_by_spin_lift(self):
        # Why the bounce matters: assuming plain gravity when the ball has backspin lift
        # makes the fit put the ball too far away, so the speed comes out too high.
        cam, ts, uv, _b, v = synthetic_delivery(az=-7.5)
        _sol, sp, _sd, _rms = fit(cam, ts, uv, K, None)
        self.assertGreater(sp - v, 1.5)

    def test_track_start_only_matters_a_little_when_anchored(self):
        cam, ts, uv, bounce, v = synthetic_delivery(speed_kmh=95, az=-9.5, seed=3)
        _s, sp_all, *_ = fit(cam, ts, uv, K, bounce)
        _s, sp_skip, *_ = fit(cam, ts[5:], uv[5:], K, bounce)
        sp_skip += K * sp_all ** 2 * (ts[5] - ts[0])
        self.assertLess(abs(sp_all - sp_skip) * 3.6, 2.0)


class BounceTests(unittest.TestCase):
    def _pts(self, vs, t0=0.0):
        return [{"t": t0 + i / 240, "u": 500.0, "v": v} for i, v in enumerate(vs)]

    def test_bounce_found_when_ball_climbs_back_up(self):
        added = self._pts([1100, 1105, 1110, 1114, 1117])
        after = self._pts([1115, 1112, 1109], t0=5 / 240)
        b = find_bounce(added, after)
        self.assertIsNotNone(b)
        self.assertEqual(b["v"], 1117)

    def test_no_bounce_from_clutter_or_too_few_points(self):
        added = self._pts([1100, 1105, 1110])
        self.assertIsNone(find_bounce(added, self._pts([1112, 1114, 1116], t0=3 / 240)))
        self.assertIsNone(find_bounce(added, self._pts([1108], t0=3 / 240)))
        self.assertIsNone(find_bounce([], []))


class DeliveryScanTests(unittest.TestCase):
    def test_bowler_strides_with_quiet_scene_make_one_candidate(self):
        t = np.arange(0, 20, 1 / 30)
        bands = np.full((len(t), 16), 0.01)
        shift = np.zeros(len(t))
        run_up = (t > 10.0) & (t < 10.8)
        bands[run_up, 12:] = 0.12  # bottom quarter: the bowler's last strides
        walk = (t > 15) & (t < 16)
        bands[walk, :] = 0.12  # everyone moving: not a delivery
        shaken = (t > 5) & (t < 6)
        bands[shaken, 12:] = 0.12
        shift[shaken] = 6.0  # camera moved: not a delivery
        cands = find_deliveries.find(t, shift, bands)
        self.assertEqual(len(cands), 1)
        self.assertAlmostEqual(cands[0]["t_start"], 10.0, delta=0.6)


if __name__ == "__main__":
    unittest.main()
