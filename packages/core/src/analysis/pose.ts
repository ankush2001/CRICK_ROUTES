import type {
  AnalysisResult,
  Calibration,
  Delivery,
  EngineMetric,
} from "./contract.generated";
export interface PoseKeypoint {
  x: number;
  y: number;
  confidence: number;
}
export interface PosePerson {
  joints: Partial<Record<PoseJoint, PoseKeypoint>>;
}
export interface PoseFrame {
  time: number;
  people: PosePerson[];
}
export interface PoseSequence {
  frames: PoseFrame[];
  sampleRate: number;
  videoFPS: number;
  width: number;
  height: number;
  durationSeconds: number;
}
export interface PoseRequest {
  sessionId: string;
  mode: AnalysisResult["context"]["mode"];
  bowlers: AnalysisResult["context"]["bowlers"];
  battingHand: AnalysisResult["input"]["battingHand"];
  captureProfile: AnalysisResult["input"]["captureProfile"];
  cameraPosition: AnalysisResult["input"]["cameraPosition"];
  calibration?: Calibration | null;
  capture?: AnalysisResult["input"]["capture"];
  slowMotionFactor: number;
}
const joints = [
  "nose",
  "leftEye",
  "rightEye",
  "leftEar",
  "rightEar",
  "neck",
  "leftShoulder",
  "rightShoulder",
  "leftElbow",
  "rightElbow",
  "leftWrist",
  "rightWrist",
  "root",
  "leftHip",
  "rightHip",
  "leftKnee",
  "rightKnee",
  "leftAnkle",
  "rightAnkle",
] as const;
export type PoseJoint = (typeof joints)[number];
const body = [
  "head",
  "neck",
  "hips",
  "leftHip",
  "rightHip",
  "leftKnee",
  "rightKnee",
  "leftAnkle",
  "rightAnkle",
  "leftWrist",
  "rightWrist",
] as const;
type Body = (typeof body)[number];
type Point = { x: number; y: number };
type Reading<T> = { value: T; confidence: number };
interface Series {
  times: number[];
  points: Record<Body, (Point | null)[]>;
  confidence: Record<Body, number[]>;
  leg: number | null;
  torso: number | null;
  presence: number;
  crowded: number;
  aspect: number;
}
interface Window {
  stanceStart: number;
  onset: number;
  shotMoment: number;
  responseEnd: number;
  start: number;
  end: number;
  confidence: number;
}
interface Measurements {
  initial?: Reading<"FORWARD" | "BACK" | "NONE">;
  stride?: Reading<number>;
  metres?: Reading<number>;
  head?: Reading<number>;
  balance?: Reading<number>;
}
const clamp = (v: number, lo = 0, hi = 1) => Math.min(hi, Math.max(lo, v));
const round = (v: number, p = 100) => Math.round(v * p) / p;
const cap = (v: number) => round(Math.min(0.8, clamp(v)));
const quality = (c: number) => clamp((c - 0.2) / 0.6);
const avg = (a: number[]) => a.reduce((s, v) => s + v, 0) / a.length;
function median(a: number[]): number | null {
  if (!a.length) return null;
  const s = [...a].sort((a, b) => a - b),
    m = Math.floor(s.length / 2);
  return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2;
}
const sub = (a: Point, b: Point): Point => ({ x: a.x - b.x, y: a.y - b.y });
const dist = (a: Point, b: Point) => Math.hypot(a.x - b.x, a.y - b.y);
const mean = (a: Point[]): Point | null =>
  a.length ? { x: avg(a.map((p) => p.x)), y: avg(a.map((p) => p.y)) } : null;
const present = <T>(v: T | null | undefined): v is T => v != null;
function indices(s: Series, lo: number, hi: number): number[] {
  const out: number[] = [];
  let left = 0,
    right = s.times.length;
  while (left < right) {
    const m = (left + right) >>> 1;
    if (s.times[m] < lo) left = m + 1;
    else right = m;
  }
  for (let i = left; i < s.times.length && s.times[i] <= hi; i++) out.push(i);
  return out;
}
function joint(
  p: PosePerson,
  name: PoseJoint,
  aspect: number,
): [Point, number] | null {
  const k = p.joints[name];
  return k && k.confidence >= 0.3
    ? [{ x: k.x * aspect, y: k.y }, k.confidence]
    : null;
}
function landmark(
  p: PosePerson,
  name: Body,
  aspect: number,
): [Point, number] | null {
  const average = (
    names: PoseJoint[],
    all: boolean,
  ): [Point, number] | null => {
    const got = names.map((n) => joint(p, n, aspect)).filter(present);
    return got.length && (!all || got.length === names.length)
      ? [mean(got.map((x) => x[0]))!, avg(got.map((x) => x[1]))]
      : null;
  };
  if (name === "head")
    return (
      joint(p, "nose", aspect) ??
      average(["leftEye", "rightEye", "leftEar", "rightEar"], false)
    );
  if (name === "neck")
    return (
      joint(p, "neck", aspect) ??
      average(["leftShoulder", "rightShoulder"], true)
    );
  if (name === "hips")
    return joint(p, "root", aspect) ?? average(["leftHip", "rightHip"], true);
  return joint(p, name, aspect);
}
function smooth(values: (Point | null)[]): (Point | null)[] {
  const filled = values.slice();
  for (let i = 0; i < values.length;) {
    if (values[i]) {
      i++;
      continue;
    }
    let j = i;
    while (j < values.length && !values[j]) j++;
    if (i > 0 && j < values.length && j - i <= 2) {
      const a = values[i - 1]!,
        b = values[j]!;
      for (let k = i; k < j; k++) {
        const f = (k - i + 1) / (j - i + 1);
        filled[k] = { x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f };
      }
    }
    i = j;
  }
  if (filled.length <= 2) return filled;
  const win = (v: (Point | null)[], i: number) =>
    v.slice(Math.max(0, i - 1), Math.min(v.length, i + 2)).filter(present);
  const med = filled.map((p, i) => {
    if (!p) return null;
    const w = win(filled, i);
    return w.length === 3
      ? { x: median(w.map((p) => p.x))!, y: median(w.map((p) => p.y))! }
      : p;
  });
  return med.map((p, i) => (p ? mean(win(med, i)) : null));
}
function series(sequence: PoseSequence): Series {
  const aspect = sequence.width / sequence.height;
  const keys = (p: PosePerson) =>
    joints
      .map((j) => p.joints[j])
      .filter(present)
      .filter((j) => j.confidence >= 0.3);
  const size = (p: PosePerson) => {
    const k = keys(p);
    return k.length < 4
      ? 0
      : (Math.max(...k.map((x) => x.y)) - Math.min(...k.map((x) => x.y))) *
          avg(k.map((x) => x.confidence));
  };
  const centre = (p: PosePerson) => {
    const k = keys(p);
    return k.length < 4
      ? null
      : mean(k.map((k) => ({ x: k.x * aspect, y: k.y })));
  };
  const biggest = sequence.frames.map((f) =>
    f.people.reduce<PosePerson | null>(
      (a, b) => (!a || size(b) > size(a) ? b : a),
      null,
    ),
  );
  const anchors = biggest
      .filter(present)
      .filter((p) => size(p) > 0)
      .map(centre)
      .filter(present),
    anchor = {
      x: median(anchors.map((p) => p.x)) ?? 0,
      y: median(anchors.map((p) => p.y)) ?? 0,
    };
  let found = 0,
    crowded = 0;
  const picked = sequence.frames.map((f) => {
    const candidates = f.people
      .map((p) => ({ p, c: centre(p), size: size(p) }))
      .filter((c) => c.c)
      .map((c) => ({ ...c, d: dist(c.c!, anchor) }));
    const best = candidates
      .filter((c) => c.d <= 0.3)
      .reduce<(typeof candidates)[number] | null>(
        (a, b) => (!a || b.d < a.d ? b : a),
        null,
      );
    if (best) {
      found++;
      if (candidates.some((c) => c.p !== best.p && c.size >= 0.6 * best.size))
        crowded++;
    }
    return best?.p;
  });
  const raw = {} as Record<Body, (Point | null)[]>,
    confidence = {} as Record<Body, number[]>,
    points = {} as Record<Body, (Point | null)[]>;
  for (const name of body) {
    const values = picked.map((p) => (p ? landmark(p, name, aspect) : null));
    raw[name] = values.map((v) => v?.[0] ?? null);
    confidence[name] = values.map((v) => v?.[1] ?? 0);
    points[name] = smooth(raw[name]);
  }
  const lengths: number[] = [],
    torsos: number[] = [];
  for (let i = 0; i < picked.length; i++) {
    for (const side of ["left", "right"] as const) {
      const h = raw[`${side}Hip`][i],
        k = raw[`${side}Knee`][i],
        a = raw[`${side}Ankle`][i];
      if (h && k && a) lengths.push(dist(h, k) + dist(k, a));
    }
    const n = raw.neck[i],
      h = raw.hips[i];
    if (n && h) torsos.push(dist(n, h));
  }
  return {
    times: sequence.frames.map((f) => f.time),
    points,
    confidence,
    leg: median(lengths),
    torso: median(torsos),
    presence: picked.length ? found / picked.length : 0,
    crowded: found ? crowded / found : 0,
    aspect,
  };
}
function windows(s: Series, duration: number): Window[] {
  const speed = (name: Body, i: number) => {
    const a = s.points[name][i - 1],
      b = s.points[name][i],
      dt = s.times[i] - s.times[i - 1];
    return a && b && dt > 0 && s.leg ? dist(a, b) / dt / s.leg : null;
  };
  const activity = s.times.map((_, i) => {
    if (!i) return null;
    const v = (
      ["head", "leftWrist", "rightWrist", "leftAnkle", "rightAnkle"] as Body[]
    )
      .map((p) => speed(p, i))
      .filter(present);
    return v.length >= 2 ? avg(v) : null;
  });
  if (activity.length > 1) activity[0] = activity[1];
  if (activity.length < 3) return [];
  const runs: [number, number][] = [];
  for (let i = 0; i < activity.length;) {
    if (activity[i] == null || activity[i]! >= 0.45) {
      i++;
      continue;
    }
    let end = i,
      j = i + 1,
      unknown = 0;
    while (j < activity.length) {
      const a = activity[j];
      if (a != null) {
        if (a < 0.45) {
          end = j;
          unknown = 0;
        } else break;
      } else if (++unknown > 2) break;
      j++;
    }
    runs.push([i, end]);
    i = end + 1;
  }
  const out: Window[] = [];
  let busy = -Infinity;
  const maxIndex = (list: number[], f: (i: number) => number) =>
    list.reduce<number | null>(
      (best, i) => (best === null || f(i) > f(best) ? i : best),
      null,
    );
  for (const [a, b] of runs) {
    const stanceStart = Math.max(s.times[a], busy),
      onset = s.times[b];
    if (onset - stanceStart < 0.6) continue;
    const search = indices(s, onset, onset + 1.5).filter((i) => i > b);
    if (!search.some((i) => (activity[i] ?? 0) > 1)) continue;
    const response = indices(s, onset, onset + 2.5).filter((i) => i > b),
      peak = maxIndex(response, (i) => activity[i] ?? 0);
    if (peak === null || activity[peak] == null) continue;
    const shot =
      maxIndex(search, (i) =>
        Math.max(speed("leftWrist", i) ?? 0, speed("rightWrist", i) ?? 0),
      ) ?? peak;
    let end = response.at(-1) ?? peak;
    for (
      let k = peak + 1;
      k + 1 < s.times.length && s.times[k] <= onset + 2.5;
      k++
    ) {
      if (
        activity[k] != null &&
        activity[k + 1] != null &&
        activity[k]! < 0.45 &&
        activity[k + 1]! < 0.45
      ) {
        end = k;
        break;
      }
    }
    const responseEnd = Math.max(s.times[end], s.times[shot]);
    let sum = 0;
    for (let i = a; i <= end; i++)
      sum += avg(
        (["head", "hips", "leftAnkle", "rightAnkle"] as Body[]).map(
          (p) => s.confidence[p][i],
        ),
      );
    const confidence = cap(
      clamp((onset - stanceStart) / 1.5, 0.4, 1) *
        clamp(activity[peak]! / 2, 0.4, 1) *
        quality(sum / (end - a + 1)),
    );
    out.push({
      stanceStart,
      onset,
      shotMoment: s.times[shot],
      responseEnd,
      start: Math.max(stanceStart, onset - 2),
      end: Math.min(duration, responseEnd + 0.8),
      confidence,
    });
    busy = responseEnd;
  }
  for (let i = 0; i < out.length - 1; i++)
    out[i].end = Math.min(out[i].end, out[i + 1].start);
  return out;
}
function direction(
  s: Series,
  w: Window[],
  request: PoseRequest,
): { sign: number; certainty: number } | null {
  const hand =
    request.battingHand === "RIGHT"
      ? 1
      : request.battingHand === "LEFT"
        ? -1
        : null;
  if (request.cameraPosition === "SIDE_ON_OFF" && hand)
    return { sign: hand, certainty: 1 };
  if (request.cameraPosition === "SIDE_ON_LEG" && hand)
    return { sign: -hand, certainty: 1 };
  if (
    ["BEHIND_BOWLER", "BEHIND_BATTER"].includes(request.cameraPosition) ||
    !s.torso
  )
    return null;
  const votes = w
    .flatMap((w) => indices(s, w.stanceStart, w.onset))
    .flatMap((i) => {
      const h = s.points.head[i],
        n = s.points.neck[i];
      if (!h || !n) return [];
      const dx = (h.x - n.x) / s.torso!;
      return Math.abs(dx) >= 0.08 ? [dx > 0 ? 1 : -1] : [];
    });
  if (votes.length < 5) return null;
  const right = votes.filter((v) => v > 0).length / votes.length,
    agreement = Math.max(right, 1 - right);
  return agreement >= 0.7
    ? { sign: right >= 0.5 ? 1 : -1, certainty: 0.7 * agreement }
    : null;
}
function measurements(
  w: Window,
  s: Series,
  dir: ReturnType<typeof direction>,
  factor: number,
  cal?: Calibration | null,
): Measurements {
  const m: Measurements = {};
  const p = (name: Body, i: number) => s.points[name][i],
    c = (name: Body, i: number) => s.confidence[name][i];
  if (dir && s.leg) {
    const ref = indices(s, Math.max(w.stanceStart, w.onset - 0.4), w.onset),
      l0 = mean(ref.map((i) => p("leftAnkle", i)).filter(present)),
      r0 = mean(ref.map((i) => p("rightAnkle", i)).filter(present));
    if (l0 && r0) {
      const left = dir.sign * l0.x >= dir.sign * r0.x,
        front: Body = left ? "leftAnkle" : "rightAnkle",
        back: Body = left ? "rightAnkle" : "leftAnkle",
        f0 = left ? l0 : r0,
        b0 = left ? r0 : l0;
      const window = indices(
          s,
          w.onset,
          Math.min(w.responseEnd, Math.max(w.shotMoment + 0.2, w.onset + 0.5)),
        ).filter((i) => s.times[i] > w.onset),
        seen = window.filter((i) => p(front, i) && p(back, i));
      if (seen.length >= 4) {
        let forward: number | null = null,
          backward: number | null = null,
          maxFront = 0,
          maxAbs = 0;
        for (const i of seen) {
          const f = (dir.sign * (p(front, i)!.x - f0.x)) / s.leg,
            b = (dir.sign * (p(back, i)!.x - b0.x)) / s.leg;
          maxFront = Math.max(maxFront, f);
          maxAbs = Math.max(maxAbs, Math.abs(f), Math.abs(b));
          if (forward === null && f >= 0.12) forward = i;
          if (backward === null && (b <= -0.12 || f <= -0.12)) backward = i;
        }
        const base =
          ((quality(avg(seen.map((i) => (c(front, i) + c(back, i)) / 2))) *
            seen.length) /
            Math.max(window.length, 1)) *
          clamp(seen.length / 6) *
          dir.certainty *
          factor;
        let value: "FORWARD" | "BACK" | "NONE" | null = null,
          margin = 0;
        if (forward !== null && backward !== null) {
          value = forward <= backward ? "FORWARD" : "BACK";
          margin = forward === backward ? 0.5 : 0.8;
        } else if (forward !== null) {
          value = "FORWARD";
          margin = clamp(maxFront / 0.24, 0.5, 1);
        } else if (backward !== null) {
          value = "BACK";
          margin = clamp(maxAbs / 0.24, 0.5, 1);
        } else if (maxAbs <= 0.05) {
          value = "NONE";
          margin = clamp(1 - maxAbs / 0.05, 0.5, 1);
        }
        const confidence = cap(base * margin);
        if (value && confidence >= 0.3) {
          m.initial = { value, confidence };
          if (value === "FORWARD") {
            const confidence = cap(base * 0.9);
            if (confidence >= 0.3)
              m.stride = { value: round(maxFront), confidence };
            if (cal) {
              const peak = seen.reduce((a, b) =>
                  p(front, b)!.x * dir.sign > p(front, a)!.x * dir.sign ? b : a,
                ),
                map = (p: Point) => {
                  const h = cal.homography,
                    u = p.x / s.aspect,
                    v = p.y;
                  if (h.length !== 9) return null;
                  const weight = h[6] * u + h[7] * v + h[8];
                  return Math.abs(weight) > 1e-9
                    ? {
                        x: (h[0] * u + h[1] * v + h[2]) / weight,
                        y: (h[3] * u + h[4] * v + h[5]) / weight,
                      }
                    : null;
                };
              const a = map(f0),
                b = map(p(front, peak)!);
              if (a && b) {
                const d = dist(a, b),
                  confidence = cap(base * 0.75);
                if (Number.isFinite(d) && d < 2.5 && confidence >= 0.3)
                  m.metres = { value: round(d), confidence };
              }
            }
          }
        }
      }
    }
  }
  if (s.torso) {
    const window = indices(s, w.onset, Math.max(w.shotMoment, w.onset + 0.5)),
      seen = window.flatMap((i) => {
        const h = p("head", i),
          hip = p("hips", i);
        return h && hip ? [{ i, relative: sub(h, hip) }] : [];
      });
    if (seen.length >= 4) {
      const moved = Math.max(
          ...seen.map((v) => dist(v.relative, seen[0].relative)),
        ),
        value = clamp(1 - moved / s.torso / 0.5),
        confidence = cap(
          ((quality(
            avg(seen.map((v) => (c("head", v.i) + c("hips", v.i)) / 2)),
          ) *
            seen.length) /
            Math.max(window.length, 1)) *
            clamp(seen.length / 6) *
            factor,
        );
      if (confidence >= 0.3) m.head = { value: round(value), confidence };
    }
  }
  if (s.leg) {
    const window = indices(s, w.shotMoment, w.shotMoment + 0.3),
      scores = window.flatMap((i) => {
        const n = p("neck", i),
          h = p("hips", i),
          l = p("leftAnkle", i),
          r = p("rightAnkle", i);
        if (!n || !h || !l || !r) return [];
        const centre = (n.x + h.x) / 2,
          outside =
            Math.max(
              0,
              Math.min(l.x, r.x) - centre,
              centre - Math.max(l.x, r.x),
            ) / s.leg!;
        return [{ i, value: clamp(1 - outside / 0.3) }];
      });
    if (
      scores.length >= Math.max(2, Math.min(4, window.length)) &&
      scores.length
    ) {
      const q = quality(
          avg(
            scores.map((v) =>
              avg(
                (["neck", "hips", "leftAnkle", "rightAnkle"] as Body[]).map(
                  (p) => c(p, v.i),
                ),
              ),
            ),
          ),
        ),
        confidence = cap(
          ((q * scores.length) / Math.max(window.length, 1)) *
            clamp(scores.length / 4) *
            factor,
        );
      if (confidence >= 0.3)
        m.balance = {
          value: round(avg(scores.map((v) => v.value))),
          confidence,
        };
    }
  }
  return m;
}
function validateSequence(input: PoseSequence) {
  if (
    !input ||
    ![
      input.sampleRate,
      input.videoFPS,
      input.width,
      input.height,
      input.durationSeconds,
    ].every((v) => Number.isFinite(v) && v > 0) ||
    !Array.isArray(input.frames) ||
    input.frames.length > 20_000
  )
    throw new Error("Invalid or oversized pose sequence");
  let previous = -Infinity;
  for (const f of input.frames) {
    if (
      !Number.isFinite(f.time) ||
      f.time < 0 ||
      f.time < previous ||
      f.time > input.durationSeconds + 0.1 ||
      !Array.isArray(f.people) ||
      f.people.length > 10
    )
      throw new Error("Invalid pose frame");
    previous = f.time;
    for (const p of f.people) {
      if (!p?.joints) throw new Error("Invalid pose person");
      for (const key of joints) {
        const v = p.joints[key];
        if (
          v &&
          (![v.x, v.y, v.confidence].every(Number.isFinite) ||
            v.x < 0 ||
            v.x > 1 ||
            v.y < 0 ||
            v.y > 1 ||
            v.confidence < 0 ||
            v.confidence > 1)
        )
          throw new Error("Invalid pose keypoint");
      }
    }
  }
}
/** Port of the pure Swift PoseAnalysis pipeline. Native detections are observations; the derived metrics are estimated. */
export function poseAnalysis(
  sequence: PoseSequence,
  request: PoseRequest,
  createdAt: string,
): AnalysisResult {
  validateSequence(sequence);
  const f = request.slowMotionFactor;
  if (!Number.isFinite(f) || f < 1 || f > 16)
    throw new Error("Invalid slow motion factor");
  const seq = {
    ...sequence,
    frames: sequence.frames.map((frame) => ({
      ...frame,
      time: frame.time / f,
    })),
    sampleRate: sequence.sampleRate * f,
    videoFPS: sequence.videoFPS * f,
    durationSeconds: sequence.durationSeconds / f,
  };
  const result: AnalysisResult = {
    analysisVersion: "1.3",
    engine: {
      id: "ondevice-pose-mlkit",
      version: "0.1.0",
      isSimulated: false,
      capabilities: ["DELIVERY_SEGMENTATION", "POSE"],
    },
    sessionId: request.sessionId,
    createdAt,
    status: "FAILED",
    input: {
      captureProfile: request.captureProfile,
      cameraPosition: request.cameraPosition,
      fps: sequence.videoFPS * request.slowMotionFactor,
      width: sequence.width,
      height: sequence.height,
      durationSeconds: sequence.durationSeconds,
      battingHand: request.battingHand,
      ...(request.calibration ? { calibration: request.calibration } : {}),
      ...(request.capture ? { capture: request.capture } : {}),
    },
    context: { mode: request.mode, bowlers: request.bowlers },
    overallConfidence: 0,
    deliveries: [],
    warnings: [],
  };
  const s = series(seq);
  if (s.presence < 0.05 || s.leg === null) {
    result.failure = {
      code: "NO_BATTER_DETECTED",
      message:
        "We couldn't find a batter's whole body in this video, so nothing was measured.",
      recovery:
        "Film side-on from a tripod with the batter's whole body, feet included, in frame, then try again.",
    };
    return result;
  }
  const w = windows(s, seq.durationSeconds);
  if (!w.length) {
    result.failure = {
      code: "NO_DELIVERIES_DETECTED",
      message:
        "We followed the batter but found no deliveries: no still stance followed by a shot.",
      recovery:
        "Keep the camera still and start recording before the bowler runs in. Very small movements cannot be picked up yet.",
    };
    return result;
  }
  const dir = direction(s, w, request),
    factor =
      request.captureProfile === "HANDHELD"
        ? 0.6
        : request.captureProfile === "BROADCAST"
          ? 0.5
          : 1,
    only = request.bowlers.length === 1 ? request.bowlers[0].id : null;
  const per = w.map((window, i) => {
    const m = measurements(window, s, dir, factor, request.calibration),
      movement: NonNullable<Delivery["movement"]> = {};
    const reading = <T>(r: Reading<T>) => ({
      ...r,
      source: "ESTIMATED" as const,
    });
    if (m.initial) movement.initial = reading(m.initial);
    if (m.stride) movement.frontFootStrideLegLengths = reading(m.stride);
    if (m.metres) movement.frontFootStrideM = reading(m.metres);
    if (m.head) movement.headStability = reading(m.head);
    if (m.balance) movement.balanceAtContact = reading(m.balance);
    const d: Delivery = {
      id: `d${String(i + 1).padStart(3, "0")}`,
      index: i + 1,
      ...(only ? { bowlerId: only } : {}),
      timing: {
        start: round(window.start * f, 1000),
        end: round(window.end * f, 1000),
      },
      ...(Object.keys(movement).length ? { movement } : {}),
      overallConfidence: round(
        avg([
          window.confidence,
          ...[m.initial, m.head, m.balance]
            .filter(present)
            .map((r) => r.confidence),
        ]),
      ),
      reviewState: "UNREVIEWED",
    };
    return { d, m };
  });
  result.deliveries = per.map((x) => x.d);
  result.overallConfidence = round(
    avg(result.deliveries.map((d) => d.overallConfidence)),
  );
  const metric = (
    id: string,
    unit: string,
    pick: (m: Measurements) => Reading<number> | undefined,
    combine: (values: number[]) => number | null,
  ): EngineMetric | null => {
    const got = per.flatMap(({ d, m }) => {
      const r = pick(m);
      return r ? [{ id: d.id, r }] : [];
    });
    return got.length
      ? {
          id,
          value: round(combine(got.map((g) => g.r.value))!),
          unit,
          sampleSize: got.length,
          confidence: round(avg(got.map((g) => g.r.confidence))),
          evidenceDeliveryIds: got.map((g) => g.id),
        }
      : null;
  };
  const metrics = [
    metric(
      "pose_forward_first_movement_share",
      "share",
      (m) =>
        m.initial
          ? {
              value: m.initial.value === "FORWARD" ? 1 : 0,
              confidence: m.initial.confidence,
            }
          : undefined,
      avg,
    ),
    metric(
      "pose_front_foot_stride_leg_lengths",
      "leg lengths",
      (m) => m.stride,
      median,
    ),
    metric("pose_head_stability", "0-1", (m) => m.head, median),
    metric("pose_balance", "0-1", (m) => m.balance, median),
  ].filter(present);
  if (metrics.length) result.metrics = metrics;
  result.warnings = [
    {
      code: "BALL_NOT_DETECTED",
      message:
        "Android on-device analysis follows body pose. Ball pitch location and speed are not measured by this engine.",
      affects: ["PITCH_LOCATION", "BALL_SPEED"],
    },
  ];
  if (w.length < 12)
    result.warnings.push({
      code: "INSUFFICIENT_DELIVERIES",
      message: `Only ${w.length} deliveries were found. Patterns need at least 12: record a longer session.`,
      affects: [],
    });
  if (request.captureProfile === "HANDHELD")
    result.warnings.push({
      code: "CAMERA_MOVING",
      message:
        "A handheld camera moves with you, so body movement is less certain. A tripod helps.",
      affects: ["POSE"],
    });
  if (seq.videoFPS < 25)
    result.warnings.push({
      code: "LOW_FPS",
      message: `At ${Math.floor(seq.videoFPS)} frames a second, quick movements are blurred and timed coarsely.`,
      affects: ["POSE", "DELIVERY_SEGMENTATION"],
    });
  if (s.crowded > 0.3)
    result.warnings.push({
      code: "MULTIPLE_BATTERS",
      message:
        "Someone else was often in frame near the batter. Check the detected deliveries.",
      affects: ["POSE", "DELIVERY_SEGMENTATION"],
    });
  result.status =
    w.length < 12
      ? "INSUFFICIENT_DATA"
      : result.overallConfidence < 0.45
        ? "LOW_CONFIDENCE"
        : "PARTIALLY_ANALYZED";
  return result;
}
