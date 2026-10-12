import type { Calibration } from "./contract.generated";
import {
  type V,
  type P,
  add,
  mul,
  sub,
  dot,
  norm,
  cross,
  col,
  columns,
  transpose,
  mv,
  mm,
  inverse3,
  rotation,
  rotationVector,
  solve,
  inverse,
} from "./ballMath";
const level = [1, 0, 0, 0, 0, -1, 0, 1, 0];
const steps = [0.5, 1e-6, 1e-6, 1e-6, 1e-5, 1e-5, 1e-5];
export class PitchCamera {
  readonly rotation: number[];
  readonly centre: V;
  constructor(
    readonly params: number[],
    readonly width: number,
    readonly height: number,
  ) {
    this.rotation = mm(rotation(params.slice(1, 4) as V), level);
    this.centre = params.slice(4, 7) as V;
  }
  project(p: V) {
    const c = mv(this.rotation, sub(p, this.centre));
    return {
      point: {
        u: (this.params[0] * c[0]) / c[2] + this.width / 2,
        v: (this.params[0] * c[1]) / c[2] + this.height / 2,
      },
      depth: c[2],
    };
  }
  ray(p: P) {
    const d = mv(transpose(this.rotation), [
      (p.u - this.width / 2) / this.params[0],
      (p.v - this.height / 2) / this.params[0],
      1,
    ]);
    return mul(d, 1 / norm(d));
  }
  plane(p: P, z = 0.036) {
    const d = this.ray(p);
    if (Math.abs(d[2]) < 1e-9) return null;
    const s = (z - this.centre[2]) / d[2];
    return s > 0 ? add(this.centre, mul(d, s)) : null;
  }
  length(p: P) {
    const q = this.plane(p);
    return q ? 20.12 - q[1] : null;
  }
  homography(hand: "LEFT" | "RIGHT") {
    const f = this.params[0],
      k = [f, 0, this.width / 2, 0, f, this.height / 2, 0, 0, 1],
      h = mm(
        k,
        columns(
          col(this.rotation, 0),
          col(this.rotation, 1),
          mv(this.rotation, mul(this.centre, -1)),
        ),
      ),
      inv = inverse3(h);
    if (!inv) return null;
    const m = mm(
      mm([hand === "LEFT" ? 1 : -1, 0, 0, 0, -1, 20.12, 0, 0, 1], inv),
      [this.width, 0, 0, 0, this.height, 0, 0, 0, 1],
    );
    return Math.abs(m[8]) > 1e-12 ? m.map((v) => v / m[8]) : m;
  }
}
export type Pair = { image: P; world: V };
export function tapsFromContract(
  cal: Calibration,
  hand: "LEFT" | "RIGHT",
  width: number,
  height: number,
): Pair[] | null {
  if (
    cal.method !== "TAP_STUMPS_BOTH_ENDS" ||
    !cal.extraImagePoints ||
    cal.extraImagePoints.length < 2
  )
    return null;
  const pts = [...cal.imagePoints, ...cal.extraImagePoints];
  if (
    pts.some(
      (p) =>
        p.length !== 2 || p.some((v) => !Number.isFinite(v) || v < 0 || v > 1),
    )
  )
    return null;
  const ids = hand === "LEFT" ? [1, 5, 4, 0, 3, 2] : [1, 4, 5, 0, 2, 3];
  const worlds: V[] = [
    [0, 0, 0],
    [-1.32, 1.22, 0],
    [1.32, 1.22, 0],
    [0, 20.12, 0],
    [-1.32, 18.9, 0],
    [1.32, 18.9, 0],
  ];
  if (pts.length >= 8) {
    ids.push(7, 6);
    worlds.push([0, 0, 0.711], [0, 20.12, 0.711]);
  }
  return ids.map((id, i) => ({
    image: { u: pts[id][0] * width, v: pts[id][1] * height },
    world: worlds[i],
  }));
}
export function fitHomography(pairs: Pair[]) {
  if (pairs.length < 4) return null;
  function normaliser(points: V[]) {
    const x = points.reduce((s, p) => s + p[0], 0) / points.length,
      y = points.reduce((s, p) => s + p[1], 0) / points.length,
      d =
        points.reduce((s, p) => s + Math.hypot(p[0] - x, p[1] - y), 0) /
        points.length,
      s = d > 1e-12 ? Math.SQRT2 / d : 1;
    return [s, 0, -s * x, 0, s, -s * y, 0, 0, 1];
  }
  const tw = normaliser(pairs.map((p) => [p.world[0], p.world[1], 1])),
    ti = normaliser(pairs.map((p) => [p.image.u, p.image.v, 1])),
    ata = Array(64).fill(0),
    atb = Array(8).fill(0);
  for (const p of pairs) {
    const a = mv(tw, [p.world[0], p.world[1], 1]),
      b = mv(ti, [p.image.u, p.image.v, 1]),
      x = a[0] / a[2],
      y = a[1] / a[2],
      u = b[0] / b[2],
      v = b[1] / b[2];
    for (const [r, rhs] of [
      [[x, y, 1, 0, 0, 0, -u * x, -u * y], u],
      [[0, 0, 0, x, y, 1, -v * x, -v * y], v],
    ] as [number[], number][]) {
      for (let i = 0; i < 8; i++) {
        atb[i] += r[i] * rhs;
        for (let j = 0; j < 8; j++) ata[i * 8 + j] += r[i] * r[j];
      }
    }
  }
  const h = solve(ata, atb),
    inv = inverse3(ti);
  return h && inv ? mm(mm(inv, [...h, 1]), tw) : null;
}
function focalFromHomography(h: number[], w: number, ht: number) {
  const a = mm([1, 0, -w / 2, 0, 1, -ht / 2, 0, 0, 1], h),
    a1 = col(a, 0),
    a2 = col(a, 1),
    p1 = a1[0] * a2[0] + a1[1] * a2[1],
    q1 = a1[2] * a2[2],
    p2 = a1[0] ** 2 + a1[1] ** 2 - a2[0] ** 2 - a2[1] ** 2,
    q2 = a1[2] ** 2 - a2[2] ** 2,
    den = p1 * p1 + p2 * p2,
    v = -(p1 * q1 + p2 * q2) / den;
  return den > 0 && v > 0 ? 1 / Math.sqrt(v) : null;
}
function decompose(h: number[], f: number, w: number, ht: number) {
  const a = mm([1 / f, 0, -w / 2 / f, 0, 1 / f, -ht / 2 / f, 0, 0, 1], h);
  let a1 = col(a, 0),
    a2 = col(a, 1),
    a3 = col(a, 2),
    lambda = 2 / (norm(a1) + norm(a2));
  if (a3[2] * lambda < 0) lambda = -lambda;
  a1 = mul(a1, lambda);
  a2 = mul(a2, lambda);
  a3 = mul(a3, lambda);
  const r1 = mul(a1, 1 / norm(a1));
  let r2 = sub(a2, mul(r1, dot(a2, r1)));
  if (norm(r2) < 1e-9) return null;
  r2 = mul(r2, 1 / norm(r2));
  const r = columns(r1, r2, cross(r1, r2)),
    centre = mv(transpose(r), mul(a3, -1)),
    params = [f, ...rotationVector(mm(r, transpose(level))), ...centre];
  return params.every(Number.isFinite) ? new PitchCamera(params, w, ht) : null;
}
function jacobian(p: number[], fn: (p: number[]) => number[]) {
  return p.map((_, i) => {
    const hi = [...p],
      lo = [...p];
    hi[i] += steps[i];
    lo[i] -= steps[i];
    const a = fn(hi),
      b = fn(lo);
    return a.map((v, j) => (v - b[j]) / (2 * steps[i]));
  });
}
export class PitchCalibration {
  constructor(
    readonly camera: PitchCamera,
    readonly covariance: number[],
    readonly rmsErrorPx: number,
    readonly usedGravity = false,
  ) {}
  lengthSigma(p: P) {
    const base = this.camera.params,
      l0 = this.camera.length(p);
    if (l0 === null) return Infinity;
    const g = base.map((_, i) => {
      const q = [...base];
      q[i] += steps[i] * 10;
      const l = new PitchCamera(
        q,
        this.camera.width,
        this.camera.height,
      ).length(p);
      return l === null ? Infinity : (l - l0) / (steps[i] * 10);
    });
    let v = 0;
    for (let a = 0; a < 7; a++)
      for (let b = 0; b < 7; b++) v += g[a] * this.covariance[a * 7 + b] * g[b];
    return Math.sqrt(Math.max(v, 0));
  }
  flightRegion(margin = 40) {
    const us: number[] = [],
      vs: number[] = [];
    for (let y = 0.5; y <= 21.5; y += 0.5)
      for (const x of [-1.8, 1.8])
        for (const z of [y < 4 ? 1.2 : y < 8 ? 0.6 : 0, 2.7]) {
          const p = this.camera.project([x, y, z]);
          if (p.depth > 0.5) {
            us.push(p.point.u);
            vs.push(p.point.v);
          }
        }
    if (!us.length)
      return { x0: 0, y0: 0, x1: this.camera.width, y1: this.camera.height };
    const x0 = Math.max(0, Math.trunc(Math.min(...us)) - margin),
      y0 = Math.max(0, Math.trunc(Math.min(...vs)) - margin);
    return {
      x0,
      y0,
      x1: Math.max(
        x0 + 2,
        Math.min(this.camera.width, Math.ceil(Math.max(...us)) + margin),
      ),
      y1: Math.max(
        y0 + 2,
        Math.min(this.camera.height, Math.ceil(Math.max(...vs)) + margin),
      ),
    };
  }
}
function refine(
  start: PitchCamera,
  pairs: Pair[],
  gravity: V | null,
  fixedFocal: boolean,
) {
  const w = start.width,
    h = start.height,
    fn = (p: number[]) => {
      const cam = new PitchCamera(p, w, h),
        r = pairs.flatMap(({ image, world }) => {
          const q = cam.project(world);
          return q.depth <= 0
            ? [1e3, 1e3]
            : [(q.point.u - image.u) / 2, (q.point.v - image.v) / 2];
        });
      if (gravity)
        r.push(
          ...mul(
            sub(mv(cam.rotation, [0, 0, -1]), gravity),
            1 / ((0.15 * Math.PI) / 180),
          ),
        );
      return r;
    };
  let p = [...start.params],
    cost = dot(fn(p), fn(p)),
    lambda = 1e-3;
  const free = Array.from(
    { length: fixedFocal ? 6 : 7 },
    (_, i) => i + (fixedFocal ? 1 : 0),
  );
  for (let iter = 0; iter < 100; iter++) {
    const j = jacobian(p, fn),
      r = fn(p),
      n = free.length,
      jtj = free.flatMap((a) => free.map((b) => dot(j[a], j[b]))),
      jtr = free.map((a) => dot(j[a], r));
    let improved = false;
    for (let trial = 0; trial < 10; trial++) {
      const damped = [...jtj];
      for (let i = 0; i < n; i++)
        damped[i * n + i] += lambda * Math.max(jtj[i * n + i], 1e-12);
      const delta = solve(
        damped,
        jtr.map((v) => -v),
      );
      if (!delta) {
        lambda *= 10;
        continue;
      }
      const q = [...p];
      free.forEach((k, a) => (q[k] += delta[a]));
      const rq = fn(q),
        c = dot(rq, rq);
      if (c < cost) {
        p = q;
        cost = c;
        lambda = Math.max(lambda / 3, 1e-9);
        improved = true;
        break;
      }
      lambda *= 4;
    }
    if (!improved || lambda > 1e8) break;
  }
  const j = jacobian(p, fn),
    r = fn(p),
    jtj = j.flatMap((a) => j.map((b) => dot(a, b)));
  if (fixedFocal) {
    for (let i = 0; i < 7; i++) {
      jtj[i] = 0;
      jtj[i * 7] = 0;
    }
    jtj[0] = 1e12;
  }
  const scale = Math.max(
      1,
      dot(r, r) / Math.max(1, r.length - (fixedFocal ? 6 : 7)),
    ),
    cov = (inverse(jtj, 7) ?? Array(49).fill(0)).map((v) => v * scale),
    cam = new PitchCamera(p, w, h),
    rms = Math.sqrt(
      pairs.reduce((s, p) => {
        const q = cam.project(p.world).point;
        return s + (q.u - p.image.u) ** 2 + (q.v - p.image.v) ** 2;
      }, 0) / pairs.length,
    );
  return { cal: new PitchCalibration(cam, cov, rms, !!gravity), cost };
}
export function fitCalibration(
  pairs: Pair[],
  width: number,
  height: number,
  options: { gravity?: V; focalPx?: number } = {},
): PitchCalibration | null {
  const h = fitHomography(pairs.filter((p) => p.world[2] === 0));
  if (!h) return null;
  const long = Math.max(width, height),
    starts = [options.focalPx ?? 0.67 * long],
    f = focalFromHomography(h, width, height);
  if (!options.focalPx && f && f > 0.3 * long && f < 3 * long) starts.push(f);
  let best: ReturnType<typeof refine> | null = null;
  const gravity = options.gravity
    ? mul(options.gravity, 1 / norm(options.gravity))
    : null;
  for (const start of starts) {
    const cam = decompose(h, start, width, height);
    if (!cam) continue;
    const got = refine(cam, pairs, gravity, !!options.focalPx);
    if (!best || got.cost < best.cost) best = got;
  }
  if (!best) return null;
  const cam = best.cal.camera;
  return cam.centre[2] > 0.2 &&
    cam.centre[2] < 15 &&
    cam.centre[1] < 1 &&
    cam.project([0, 20.12, 0]).depth > 0 &&
    cam.project([0, 0, 0]).depth > 0 &&
    best.cal.rmsErrorPx <= 8
    ? best.cal
    : null;
}
