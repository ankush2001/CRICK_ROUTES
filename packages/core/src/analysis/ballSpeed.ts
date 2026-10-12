import {
  type V,
  type P,
  add,
  mul,
  dot,
  norm,
  solve,
  inverse,
  median,
  round,
} from "./ballMath";
import { PitchCamera, PitchCalibration } from "./ballCalibration";
export interface BallPoint extends P {
  time: number;
  diameter: number | null;
  contrast: number;
}
export interface TrackedBall {
  points: BallPoint[];
  extendedCount: number;
  bounce: BallPoint | null;
  noBounce: "notSeen" | "outOfFrame" | null;
}
export interface SpeedReading {
  kph: number;
  lowKph: number;
  highKph: number;
  confidence: number;
  verticalAccel: number;
  budget: {
    fit: number;
    calibration: number;
    ballType: number;
    trackStart: number;
    bounceFrame: number;
    model: number;
  };
  frames: number;
  rmsPx: number;
}
export type SpeedGap =
  | "bounceNotFound"
  | "ballOutOfFrame"
  | "tooFewFrames"
  | "fitFailed"
  | "rangeTooWide";
const leather = (1.2 * 0.45 * 0.004015) / (2 * 0.156),
  tennis = (1.2 * 0.55 * 0.003526) / (2 * 0.057);
/** RK4 state integration in real seconds, identical drag and fitted lift model to Swift. */
export function fly(p: number[], times: number[], k: number) {
  let pos = p.slice(0, 3) as V,
    vel = p.slice(3, 6) as V;
  const acc = (v: V) => add([0, 0, p[6]], mul(v, -k * norm(v))),
    out = [pos];
  let now = times[0] ?? 0;
  for (const target of times.slice(1)) {
    const n = Math.max(1, Math.ceil((target - now) * 240)),
      h = (target - now) / n;
    for (let i = 0; i < n; i++) {
      const k1v = acc(vel),
        k1p = vel,
        k2v = acc(add(vel, mul(k1v, h / 2))),
        k2p = add(vel, mul(k1v, h / 2)),
        k3v = acc(add(vel, mul(k2v, h / 2))),
        k3p = add(vel, mul(k2v, h / 2)),
        k4v = acc(add(vel, mul(k3v, h))),
        k4p = add(vel, mul(k3v, h));
      pos = add(
        pos,
        mul(add(add(k1p, mul(k2p, 2)), add(mul(k3p, 2), k4p)), h / 6),
      );
      vel = add(
        vel,
        mul(add(add(k1v, mul(k2v, 2)), add(mul(k3v, 2), k4v)), h / 6),
      );
    }
    now = target;
    out.push(pos);
  }
  return { pos: out, vel };
}
function lm(start: number[], fn: (p: number[]) => number[]) {
  let p = [...start],
    r = fn(p);
  if (!r.every(Number.isFinite)) return null;
  let cost = dot(r, r),
    lambda = 1e-3;
  const scale = [1, 1, 1, 10, 10, 10, 3],
    jacobian = (p: number[]) =>
      p.map((_, i) => {
        const h = 1e-6 * Math.max(scale[i], Math.abs(p[i])),
          hi = [...p],
          lo = [...p];
        hi[i] += h;
        lo[i] -= h;
        const a = fn(hi),
          b = fn(lo);
        return a.map((v, j) => (v - b[j]) / (2 * h));
      });
  let jac = jacobian(p);
  for (let iter = 0; iter < 200; iter++) {
    const jtj = jac.flatMap((a) => jac.map((b) => dot(a, b))),
      jtr = jac.map((a) => dot(a, r));
    let improved = false;
    for (let t = 0; t < 12; t++) {
      const damped = [...jtj];
      for (let i = 0; i < 7; i++)
        damped[i * 7 + i] += lambda * Math.max(jtj[i * 7 + i], 1e-12);
      const delta = solve(
        damped,
        jtr.map((v) => -v),
      );
      if (!delta) {
        lambda *= 10;
        continue;
      }
      const q = p.map((v, i) => v + delta[i]),
        rq = fn(q),
        c = dot(rq, rq);
      if (Number.isFinite(c) && c < cost) {
        const gain = cost - c;
        p = q;
        r = rq;
        cost = c;
        lambda = Math.max(lambda / 3, 1e-12);
        improved = true;
        if (gain < 1e-12 * Math.max(cost, 1)) return { p, r, jac: jacobian(p) };
        break;
      }
      lambda *= 4;
    }
    if (!improved || lambda > 1e10) break;
    jac = jacobian(p);
  }
  return { p, r, jac: jacobian(p) };
}
interface FlightFit {
  params: number[];
  speed: number;
  speedSD: number;
  rmsPx: number;
  kept: number[];
}
export function fitFlight(
  cam: PitchCamera,
  rel: number[],
  uv: P[],
  k: number,
  tb: number,
  radius = 0.036,
  robust = true,
  start?: number[],
): FlightFit | null {
  if (rel.length < 8 || rel.length !== uv.length) return null;
  let x = start
      ? [...start]
      : [...add(cam.centre, mul(cam.ray(uv[0]), 4.5)), 0, 30, -1, -9.81],
    kept = rel.map((_, i) => i);
  const residuals = (idx: number[], soft: boolean) => (p: number[]) => {
    const times = idx.map((i) => rel[i]),
      obs = idx.map((i) => uv[i]),
      extra = tb > times[times.length - 1],
      all = extra ? [...times, tb] : times,
      path = fly(p, all, k).pos,
      r: number[] = [];
    for (let i = 0; i < obs.length; i++) {
      const q = cam.project(path[i]);
      if (q.depth <= 0.1) {
        r.push(1e3, 1e3);
        continue;
      }
      let du = q.point.u - obs[i].u,
        dv = q.point.v - obs[i].v;
      if (soft) {
        const loss = (r: number) =>
          Math.sign(r) *
          1.5 *
          Math.sqrt(2 * (Math.sqrt(1 + (r / 1.5) ** 2) - 1));
        du = loss(du);
        dv = loss(dv);
      }
      r.push(du, dv);
    }
    const zb = extra ? path[path.length - 1][2] : fly(p, [0, tb], k).pos[1][2];
    r.push((zb - radius) / 0.02);
    return r;
  };
  if (robust)
    for (let i = 0; i < 3; i++) {
      const s = lm(x, residuals(kept, true));
      if (!s) return null;
      x = s.p;
      const plain = residuals(kept, false)(x),
        pix = kept.map((_, i) => Math.hypot(plain[2 * i], plain[2 * i + 1])),
        sigma = Math.max(median(pix) / 0.6745, 0.5),
        keep = kept.filter((_, i) => pix[i] < 4 * sigma);
      if (keep.length === kept.length) break;
      if (keep.length < 8) return null;
      kept = keep;
    }
  const s = lm(x, residuals(kept, false));
  if (!s) return null;
  x = s.p;
  const n = kept.length,
    pixSq = dot(s.r.slice(0, 2 * n), s.r.slice(0, 2 * n)),
    s2 = Math.max(pixSq / Math.max(1, 2 * n - 7), 0.25),
    jtj = s.jac.flatMap((a) =>
      s.jac.map((b) =>
        a.reduce((v, x, row) => v + x * b[row] * (row < 2 * n ? 1 / s2 : 1), 0),
      ),
    ),
    cov = inverse(jtj, 7);
  if (!cov) return null;
  const v = x.slice(3, 6) as V,
    sp = norm(v);
  if (!Number.isFinite(sp) || sp <= 0) return null;
  const g = mul(v, 1 / sp);
  let variance = 0;
  for (let a = 0; a < 3; a++)
    for (let b = 0; b < 3; b++)
      variance += g[a] * cov[(a + 3) * 7 + b + 3] * g[b];
  return {
    params: x,
    speed: sp,
    speedSD: Math.sqrt(Math.max(0, variance)),
    rmsPx: Math.sqrt(pixSq / Math.max(1, 2 * n)),
    kept,
  };
}
export function measureSpeed(
  ball: TrackedBall,
  cal: PitchCalibration,
  fps: number,
  ballType?: "LEATHER" | "TENNIS",
): { speed: SpeedReading } | { gap: SpeedGap } {
  if (!ball.bounce)
    return {
      gap: ball.noBounce === "outOfFrame" ? "ballOutOfFrame" : "bounceNotFound",
    };
  const pre = ball.points.filter((p) => p.time <= ball.bounce!.time + 1e-6);
  if (pre.length < 20) return { gap: "tooFewFrames" };
  const t0 = pre[0].time,
    rel = pre.map((p) => p.time - t0),
    uv = pre.map((p) => ({ u: p.u, v: p.v })),
    tb = ball.bounce.time - t0,
    k = ballType === "TENNIS" ? tennis : leather,
    radius = ballType === "TENNIS" ? 0.0335 : 0.036,
    cam = cal.camera,
    base = fitFlight(cam, rel, uv, k, tb, radius);
  if (
    !base ||
    base.rmsPx > 3 ||
    base.speed * 3.6 < 30 ||
    base.speed * 3.6 > 170 ||
    base.params[6] < -18 ||
    base.params[6] > -3
  )
    return { gap: "fitFailed" };
  const sp = base.speed,
    keptRel = base.kept.map((i) => rel[i]),
    keptUV = base.kept.map((i) => uv[i]);
  const refit = (c = cam, kk = k, b = tb, skip = 0) => {
    const r = keptRel.slice(skip).map((v) => v - keptRel[skip]);
    let start = [...base.params];
    if (skip) {
      const s = fly(base.params, [0, keptRel[skip]], kk);
      start = [...s.pos[1], ...s.vel, base.params[6]];
    }
    return fitFlight(
      c,
      r,
      keptUV.slice(skip),
      kk,
      b - keptRel[skip],
      radius,
      false,
      start,
    );
  };
  const grad = Array(7).fill(0);
  for (let i = 0; i < 7; i++) {
    const sd = Math.sqrt(Math.max(cal.covariance[i * 7 + i], 0));
    if (sd <= 0) continue;
    const p = [...cam.params];
    p[i] += sd;
    const fit = refit(new PitchCamera(p, cam.width, cam.height));
    if (!fit) return { gap: "fitFailed" };
    grad[i] = (fit.speed - sp) / sd;
  }
  let calibVar = 0;
  for (let a = 0; a < 7; a++)
    for (let b = 0; b < 7; b++)
      calibVar += grad[a] * cal.covariance[a * 7 + b] * grad[b];
  const otherK = ballType ? k * 1.2 : tennis,
    ballShift = (refit(cam, otherK)?.speed ?? sp) - sp,
    skip = Math.min(5, Math.max(0, keptRel.length - 20));
  let skipShift = 0;
  if (skip) {
    const f = refit(cam, k, tb, skip);
    if (f) skipShift = f.speed + k * sp * sp * keptRel[skip] - sp;
  }
  const frame = 1 / Math.max(fps, 1),
    bounceShift = Math.max(
      ...[-1, 1].map((s) => {
        const f = refit(cam, k, tb + s * frame);
        return f ? Math.abs(f.speed - sp) : 0;
      }),
    ),
    budget = {
      fit: 1.96 * base.speedSD * 3.6,
      calibration: 1.96 * Math.sqrt(Math.max(calibVar, 0)) * 3.6,
      ballType: Math.abs(ballShift) * 3.6,
      trackStart: Math.abs(skipShift) * 3.6,
      bounceFrame: bounceShift * 3.6,
      model: 1.96 * 3,
    },
    half = Math.sqrt(Object.values(budget).reduce((s, v) => s + v * v, 0));
  if (!Number.isFinite(half) || half > 15) return { gap: "rangeTooWide" };
  const confidence = round(
    Math.max(0, Math.min(0.75, half <= 3 ? 1 : 1 - (0.7 * (half - 3)) / 12)),
  );
  return {
    speed: {
      kph: round(sp * 3.6, 10),
      lowKph: round(sp * 3.6 - half, 10),
      highKph: round(sp * 3.6 + half, 10),
      confidence,
      verticalAccel: round(base.params[6]),
      budget: Object.fromEntries(
        Object.entries(budget).map(([k, v]) => [k, round(v, 10)]),
      ) as SpeedReading["budget"],
      frames: base.kept.length,
      rmsPx: round(base.rmsPx),
    },
  };
}
