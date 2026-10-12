/** Direct port of CRCore BallMath: small dense systems, no external numeric runtime. */
export type V = [number, number, number];
export type P = { u: number; v: number };
export const add = (a: V, b: V): V => [a[0] + b[0], a[1] + b[1], a[2] + b[2]];
export const mul = (a: V, s: number): V => [a[0] * s, a[1] * s, a[2] * s];
export const sub = (a: V, b: V): V => add(a, mul(b, -1));
export const dot = (a: number[], b: number[]) =>
  a.reduce((s, x, i) => s + x * b[i], 0);
export const norm = (a: V) => Math.sqrt(dot(a, a));
export const cross = (a: V, b: V): V => [
  a[1] * b[2] - a[2] * b[1],
  a[2] * b[0] - a[0] * b[2],
  a[0] * b[1] - a[1] * b[0],
];
export const col = (m: number[], i: number): V => [m[i], m[i + 3], m[i + 6]];
export const rows = (a: V, b: V, c: V) => [...a, ...b, ...c];
export const transpose = (m: number[]) => [
  m[0],
  m[3],
  m[6],
  m[1],
  m[4],
  m[7],
  m[2],
  m[5],
  m[8],
];
export const columns = (a: V, b: V, c: V) => transpose(rows(a, b, c));
export const mv = (m: number[], v: V): V => [
  dot(m.slice(0, 3), v),
  dot(m.slice(3, 6), v),
  dot(m.slice(6, 9), v),
];
export const mm = (a: number[], b: number[]) =>
  columns(mv(a, col(b, 0)), mv(a, col(b, 1)), mv(a, col(b, 2)));
export function inverse3(m: number[]) {
  const a = col(m, 0),
    b = col(m, 1),
    c = col(m, 2),
    d = dot(a, cross(b, c));
  return Math.abs(d) < 1e-15
    ? null
    : rows(
        mul(cross(b, c), 1 / d),
        mul(cross(c, a), 1 / d),
        mul(cross(a, b), 1 / d),
      );
}
export function rotation(v: V) {
  const t = norm(v);
  if (t < 1e-12) return [1, -v[2], v[1], v[2], 1, -v[0], -v[1], v[0], 1];
  const [x, y, z] = mul(v, 1 / t),
    c = Math.cos(t),
    s = Math.sin(t),
    a = 1 - c;
  return [
    c + x * x * a,
    x * y * a - z * s,
    x * z * a + y * s,
    y * x * a + z * s,
    c + y * y * a,
    y * z * a - x * s,
    z * x * a - y * s,
    z * y * a + x * s,
    c + z * z * a,
  ];
}
export function rotationVector(r: number[]): V {
  const t = Math.acos(Math.max(-1, Math.min(1, (r[0] + r[4] + r[8] - 1) / 2))),
    w: V = [r[7] - r[5], r[2] - r[6], r[3] - r[1]];
  if (t < 1e-9) return mul(w, 0.5);
  if (Math.PI - t < 1e-5) {
    const a = [...r];
    a[0]++;
    a[4]++;
    a[8]++;
    const vs = [col(a, 0), col(a, 1), col(a, 2)].sort(
      (a, b) => norm(b) - norm(a),
    );
    return mul(vs[0], t / norm(vs[0]));
  }
  return mul(w, t / (2 * Math.sin(t)));
}
export function solve(a: number[], b: number[]): number[] | null {
  const n = b.length,
    m = [...a],
    r = [...b];
  for (let k = 0; k < n; k++) {
    let p = k;
    for (let i = k + 1; i < n; i++)
      if (Math.abs(m[i * n + k]) > Math.abs(m[p * n + k])) p = i;
    if (Math.abs(m[p * n + k]) < 1e-300) return null;
    for (let j = k; j < n; j++)
      [m[k * n + j], m[p * n + j]] = [m[p * n + j], m[k * n + j]];
    [r[k], r[p]] = [r[p], r[k]];
    for (let i = k + 1; i < n; i++) {
      const f = m[i * n + k] / m[k * n + k];
      for (let j = k + 1; j < n; j++) m[i * n + j] -= f * m[k * n + j];
      r[i] -= f * r[k];
    }
  }
  const x = Array(n).fill(0);
  for (let i = n - 1; i >= 0; i--) {
    let v = r[i];
    for (let j = i + 1; j < n; j++) v -= m[i * n + j] * x[j];
    x[i] = v / m[i * n + i];
  }
  return x.every(Number.isFinite) ? x : null;
}
export function inverse(a: number[], n: number) {
  const out = Array(n * n).fill(0);
  for (let j = 0; j < n; j++) {
    const b = Array(n).fill(0);
    b[j] = 1;
    const x = solve(a, b);
    if (!x) return null;
    for (let i = 0; i < n; i++) out[i * n + j] = x[i];
  }
  return out;
}
export const median = (values: number[]) => {
  const a = [...values].sort((a, b) => a - b),
    i = Math.floor(a.length / 2);
  return !a.length ? 0 : a.length % 2 ? a[i] : (a[i - 1] + a[i]) / 2;
};
export const round = (x: number, n = 100) =>
  (Math.sign(x) * Math.round(Math.abs(x) * n)) / n;
export function normalCDF(z: number) {
  const x = Math.abs(z) / Math.SQRT2,
    t = 1 / (1 + 0.3275911 * x),
    erf =
      1 -
      ((((1.061405429 * t - 1.453152027) * t + 1.421413741) * t - 0.284496736) *
        t +
        0.254829592) *
        t *
        Math.exp(-x * x);
  return 0.5 * (1 + Math.sign(z) * erf);
}
