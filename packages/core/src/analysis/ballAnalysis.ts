import type {
  AnalysisResult,
  Delivery,
  Warning,
  EngineMetric,
  Capture,
  Calibration,
} from "./contract.generated";
import type { PoseRequest } from "./pose";
import {
  fitCalibration,
  tapsFromContract,
  type PitchCalibration,
} from "./ballCalibration";
import {
  measureSpeed,
  type TrackedBall,
  type SpeedReading,
  type SpeedGap,
} from "./ballSpeed";
import { normalCDF, round, median } from "./ballMath";
import pace from "../../../../contract/config/zones.pace.json";
import spin from "../../../../contract/config/zones.spin.json";
export interface BallRequest extends PoseRequest {
  calibrationSegments?: readonly {
    start: number;
    calibration: Calibration | null | undefined;
    gravity?: number[] | null;
  }[];
  capture?: Capture;
  ballType?: "LEATHER" | "TENNIS";
}
export interface BallMetadata {
  width: number;
  height: number;
  fps: number;
  durationSeconds: number;
}
export type BallPrepared =
  | {
      skipped:
        | "notBehindBowler"
        | "lowFPS"
        | "lensNotCorrected"
        | "noCalibration"
        | "calibrationFailed"
        | "cameraMoved";
      fps: number;
    }
  | {
      calibration: PitchCalibration;
      region: { x0: number; y0: number; x1: number; y1: number };
      target: { u: number; v: number };
      fps: number;
    };
export interface BallOutput {
  timeBase: "realSeconds";
  width: number;
  height: number;
  videoFPS: number;
  durationSeconds: number;
  candidatesChecked: number;
  tracks: TrackedBall[];
}
export function prepareBallAnalysis(
  request: BallRequest,
  metadata: BallMetadata,
): BallPrepared {
  const fps = metadata.fps * request.slowMotionFactor;
  if (request.cameraPosition !== "BEHIND_BOWLER")
    return { skipped: "notBehindBowler", fps };
  if (fps < 120) return { skipped: "lowFPS", fps };
  const segments = request.calibrationSegments;
  if (
    segments?.length &&
    (segments.length !== 1 ||
      segments[0].start !== 0 ||
      !segments[0].calibration)
  )
    return { skipped: "cameraMoved", fps };
  const tappedCalibration = segments?.length
    ? segments[0].calibration
    : request.calibration;
  if (request.capture?.lensMode === "WIDE")
    return { skipped: "lensNotCorrected", fps };
  if (tappedCalibration?.method !== "TAP_STUMPS_BOTH_ENDS")
    return { skipped: "noCalibration", fps };
  const pairs = tapsFromContract(
    tappedCalibration,
    request.battingHand,
    metadata.width,
    metadata.height,
  );
  let calibration = pairs
    ? fitCalibration(pairs, metadata.width, metadata.height)
    : null;
  if (!calibration) return { skipped: "calibrationFailed", fps };
  // Match Swift's checked-gravity prior: use the sensor only when it agrees with the taps.
  const gravity = segments?.[0]?.gravity;
  if (
    pairs &&
    gravity?.length === 3 &&
    gravity.every(Number.isFinite) &&
    Math.hypot(...gravity) > 0.5
  ) {
    const constrained = fitCalibration(pairs, metadata.width, metadata.height, {
      gravity: gravity as [number, number, number],
    });
    if (constrained && constrained.rmsErrorPx <= calibration.rmsErrorPx + 1)
      calibration = constrained;
  }
  const region = calibration.flightRegion();
  const target = calibration.camera.project([0, 20.12, 0]).point;
  if (
    region.x0 < 0 ||
    region.y0 < 0 ||
    region.x1 > metadata.width ||
    region.y1 > metadata.height ||
    region.x1 <= region.x0 ||
    region.y1 <= region.y0 ||
    !Number.isFinite(target.u) ||
    !Number.isFinite(target.v) ||
    target.u < 0 ||
    target.v < 0 ||
    target.u >= metadata.width ||
    target.v >= metadata.height
  )
    return { skipped: "calibrationFailed", fps };
  return { calibration, region, target, fps };
}
interface MeasuredBall {
  ball: TrackedBall;
  trackConfidence: number;
  length?: { metres: number; sigma: number; confidence: number };
  gap?: "bounceNotFound" | "ballOutOfFrame" | "tooUncertain";
  speed?: SpeedReading;
  speedGap?: SpeedGap | "phoneMoved";
}
export function measureBall(
  ball: TrackedBall,
  cal: PitchCalibration,
  fps: number,
  request: BallRequest,
): MeasuredBall {
  const d: MeasuredBall = {
      ball,
      trackConfidence: round(Math.min(0.75, ball.points.length / 60)),
    },
    b = ball.bounce;
  if (!b)
    d.gap =
      ball.noBounce === "outOfFrame" ? "ballOutOfFrame" : "bounceNotFound";
  else {
    const l = cal.camera.length(b);
    if (l === null) d.gap = "ballOutOfFrame";
    else {
      const len = (u: number, v: number) => cal.camera.length({ u, v }),
        du = ((len(b.u + 1, b.v) ?? l) - (len(b.u - 1, b.v) ?? l)) / 2,
        dv = ((len(b.u, b.v + 1) ?? l) - (len(b.u, b.v - 1) ?? l)) / 2,
        i = ball.points.findIndex((p) => p.time === b.time),
        prev = i > 0 ? len(ball.points[i - 1].u, ball.points[i - 1].v) : null,
        timing = prev === null ? 0 : Math.abs(prev - l) / 2,
        sigma = Math.hypot(du, dv, timing, cal.lengthSigma(b), 0.1),
        tight = sigma <= 0.15 ? 1 : 1 - (0.7 * (sigma - 0.15)) / 0.85,
        config =
          request.bowlers.length === 1
            ? request.bowlers[0].type === "SPIN"
              ? spin
              : pace
            : null,
        band = config?.length.find(
          (b) =>
            (b.minM === null || l >= b.minM) && (b.maxM === null || l < b.maxM),
        ),
        zoneProb = band
          ? (band.maxM === null
              ? 1
              : normalCDF((band.maxM - l) / Math.max(sigma, 1e-6))) -
            (band.minM === null
              ? 0
              : normalCDF((band.minM - l) / Math.max(sigma, 1e-6)))
          : 1,
        confidence = round(Math.max(0, Math.min(0.75, tight, zoneProb)));
      if (Number.isFinite(sigma) && confidence >= 0.3)
        d.length = { metres: round(l), sigma: round(sigma), confidence };
      else d.gap = "tooUncertain";
    }
  }
  const speed = measureSpeed(ball, cal, fps, request.ballType);
  if ("speed" in speed) d.speed = speed.speed;
  else d.speedGap = speed.gap;
  return d;
}
function validateOutput(
  output: BallOutput,
  prepared: Extract<BallPrepared, { calibration: PitchCalibration }>,
  request: BallRequest,
) {
  if (
    output.timeBase !== "realSeconds" ||
    output.width !== prepared.calibration.camera.width ||
    output.height !== prepared.calibration.camera.height ||
    !Number.isFinite(output.videoFPS) ||
    output.videoFPS <= 0 ||
    !Number.isFinite(output.durationSeconds) ||
    output.durationSeconds <= 0 ||
    Math.abs(output.videoFPS * request.slowMotionFactor - prepared.fps) > 0.1 ||
    !Array.isArray(output.tracks) ||
    output.tracks.length > 2000
  )
    throw Error("Invalid native ball metadata");
  const duration = output.durationSeconds / request.slowMotionFactor;
  for (const b of output.tracks) {
    if (
      !Array.isArray(b.points) ||
      b.points.length < 1 ||
      b.points.length > 2000 ||
      !Number.isInteger(b.extendedCount) ||
      b.extendedCount < 0 ||
      b.extendedCount > b.points.length ||
      !["notSeen", "outOfFrame", null].includes(b.noBounce)
    )
      throw Error("Invalid native ball track");
    let prev = -1;
    for (const p of b.points) {
      if (
        ![p.time, p.u, p.v, p.contrast].every(Number.isFinite) ||
        p.time < 0 ||
        p.time > duration + 0.02 ||
        p.time <= prev ||
        p.u < 0 ||
        p.u >= output.width ||
        p.v < 0 ||
        p.v >= output.height ||
        (p.diameter !== null &&
          (!Number.isFinite(p.diameter) || p.diameter <= 0))
      )
        throw Error("Invalid native ball point");
      prev = p.time;
    }
    if (
      b.bounce &&
      !b.points.some(
        (p) =>
          p.time === b.bounce!.time &&
          p.u === b.bounce!.u &&
          p.v === b.bounce!.v,
      )
    )
      throw Error("Bounce does not belong to track");
  }
}
const mean = (a: number[]) => a.reduce((s, v) => s + v, 0) / a.length;
const gapText: Record<SpeedGap | "phoneMoved", string> = {
  phoneMoved: "the phone moved or calibration changed during the ball flight",
  bounceNotFound: "no bounce was seen, so speed has no distance anchor",
  ballOutOfFrame: "the ball left the picture before bouncing",
  tooFewFrames: "too few frames tracked between release and bounce",
  fitFailed: "the flight fit failed to measure a plausible speed",
  rangeTooWide: "the speed range was too wide to report",
};
/** Native points are real seconds. Stored result timings remain source-file seconds. */
function combineBallAnalysis(
  output: BallOutput | null,
  prepared: BallPrepared,
  poseResult: AnalysisResult,
  request: BallRequest,
  measuredOverride?: MeasuredBall[],
): AnalysisResult {
  // The versioned analysis contract is JSON data; this also works on Hermes builds
  // without a global structuredClone implementation.
  const result = JSON.parse(JSON.stringify(poseResult)) as AnalysisResult;
  if (request.capture) result.input.capture = request.capture;
  const warn = (
    code: Warning["code"],
    message: string,
    affects: Warning["affects"] = ["PITCH_LOCATION", "BALL_SPEED"],
  ) => result.warnings.push({ code, message, affects });
  if ("skipped" in prepared) {
    const why = prepared.skipped;
    if (why === "cameraMoved")
      warn(
        "CAMERA_MOVING",
        "The phone moved or this interval has no usable calibration. Length and speed were left unmeasured until recalibration.",
      );
    if (why === "lowFPS")
      warn(
        "LOW_FPS",
        `Pitch length and speed need 120 frames a second or more (240 is best); this video is ${Math.round(prepared.fps)}.`,
      );
    if (why === "noCalibration" || why === "calibrationFailed")
      warn(
        "STUMPS_NOT_VISIBLE",
        "Length and speed need clear taps on the stumps and crease ends at both ends of the pitch. Recalibrate the stationary phone.",
      );
    if (why === "lensNotCorrected")
      warn(
        "LENS_NOT_CORRECTED",
        "This uncorrected wide lens bends the pitch. Length and speed are not measurable; use Standard or Dewarp view.",
      );
    return result;
  }
  if (!output) throw Error("Ball output missing after calibration");
  validateOutput(output, prepared, request);
  const measured =
    measuredOverride ??
    output.tracks.map((b) =>
      measureBall(b, prepared.calibration, prepared.fps, request),
    );
  result.engine.version = "0.3.0";
  result.engine.capabilities = Array.from(
    new Set([...result.engine.capabilities, "PITCH_LOCATION"]),
  );
  result.warnings = result.warnings.filter(
    (w) => w.code !== "INSUFFICIENT_DELIVERIES",
  );
  if (!measured.length) {
    warn(
      "BALL_NOT_DETECTED",
      "No bowled ball was found in this video. Keep the phone still behind the bowler with the whole pitch in view.",
    );
    if (result.status === "FAILED") return result;
  }
  const factor = request.slowMotionFactor,
    items: { delivery: Delivery; poseId: string | null }[] = (
      result.status === "FAILED" ? [] : result.deliveries
    ).map((delivery) => ({ delivery, poseId: delivery.id })),
    used = new Set<number>();
  function attach(b: MeasuredBall, d: Delivery) {
    const release = round(b.ball.points[0].time * factor, 1000);
    d.timing.release = release;
    const bounce = b.ball.bounce?.time;
    if (bounce !== undefined) {
      const time = bounce * factor;
      if (time > d.timing.end && (b.length || b.speed))
        d.timing.end = round(time + 0.05 * factor, 1000);
      if (time <= d.timing.end) d.timing.bounce = round(time, 1000);
    }
    const confidence = [d.overallConfidence],
      ball: NonNullable<Delivery["ball"]> = {};
    if (b.length) {
      ball.lengthM = {
        value: b.length.metres,
        confidence: b.length.confidence,
        source: "ESTIMATED",
      };
      confidence.push(b.length.confidence);
    }
    if (b.speed) {
      ball.speedKph = {
        value: b.speed.kph,
        confidence: b.speed.confidence,
        source: "ESTIMATED",
      };
      ball.speedRangeKph = [b.speed.lowKph, b.speed.highKph];
      ball.speedMethod = "BOUNCE_FIT";
      confidence.push(b.speed.confidence);
    }
    if (Object.keys(ball).length) d.ball = ball;
    d.overallConfidence = round(mean(confidence));
  }
  for (const b of measured) {
    const release = b.ball.points[0].time * factor,
      i = items.findIndex(
        (item, i) =>
          !used.has(i) &&
          item.poseId !== null &&
          item.delivery.timing.start <= release &&
          release <= item.delivery.timing.end,
      );
    if (i >= 0) {
      used.add(i);
      attach(b, items[i].delivery);
    } else {
      const d: Delivery = {
        id: "tmp",
        index: 0,
        timing: {
          start: Math.max(0, release - factor),
          end: Math.min(
            output.durationSeconds,
            b.ball.points[b.ball.points.length - 1].time * factor +
              0.6 * factor,
          ),
        },
        overallConfidence: b.trackConfidence,
        reviewState: "UNREVIEWED",
      };
      if (request.bowlers.length === 1) d.bowlerId = request.bowlers[0].id;
      attach(b, d);
      items.push({ delivery: d, poseId: null });
    }
  }
  items.sort((a, b) => a.delivery.timing.start - b.delivery.timing.start);
  let k = 0;
  while (k + 1 < items.length) {
    const a = items[k].delivery.timing,
      next = items[k + 1],
      need =
        items[k].poseId === null
          ? a.bounce === undefined
            ? a.end
            : round(a.bounce + 0.05 * factor, 1000)
          : a.end;
    if (
      next.poseId !== null &&
      next.delivery.timing.release === undefined &&
      a.release !== undefined &&
      need > next.delivery.timing.start
    ) {
      if (need < next.delivery.timing.end) next.delivery.timing.start = need;
      else {
        items.splice(k + 1, 1);
        continue;
      }
    }
    k++;
  }
  const merged: typeof items = [];
  for (let i = 0; i < items.length; i++) {
    const item = items[i],
      d = item.delivery;
    if (item.poseId === null) {
      if (merged.length)
        d.timing.start = Math.max(
          d.timing.start,
          merged[merged.length - 1].delivery.timing.end,
        );
      if (i + 1 < items.length)
        d.timing.end = Math.min(
          d.timing.end,
          items[i + 1].delivery.timing.start,
        );
      if (
        d.timing.release !== undefined &&
        (d.timing.release < d.timing.start || d.timing.release > d.timing.end)
      )
        continue;
    } else if (
      i + 1 < items.length &&
      d.timing.end > items[i + 1].delivery.timing.start
    )
      d.timing.end = Math.max(
        d.timing.start,
        items[i + 1].delivery.timing.start,
      );
    if (d.timing.bounce !== undefined && d.timing.bounce > d.timing.end)
      delete d.timing.bounce;
    if (
      d.timing.bounce === undefined &&
      d.ball &&
      (d.ball.lengthM || d.ball.speedKph)
    ) {
      delete d.ball.lengthM;
      delete d.ball.speedKph;
      delete d.ball.speedRangeKph;
      delete d.ball.speedMethod;
      if (!d.ball.pitch) delete d.ball;
    }
    merged.push(item);
  }
  const ids = new Map<string, string>();
  result.deliveries = merged.map((item, i) => {
    const d = item.delivery;
    d.id = `d${String(i + 1).padStart(3, "0")}`;
    d.index = i + 1;
    d.timing.start = round(d.timing.start, 1000);
    d.timing.end = round(d.timing.end, 1000);
    if (item.poseId) ids.set(item.poseId, d.id);
    return d;
  });
  for (const d of result.deliveries) {
    const b = measured.find(
      (b) =>
        Math.abs(
          round(b.ball.points[0].time * factor, 1000) -
            (d.timing.release ?? -1),
        ) < 1e-6,
    );
    if (!b) continue;
    if (b.gap === "bounceNotFound")
      warn(
        "BOUNCE_NOT_FOUND",
        `Ball ${d.index}: no bounce was seen, so length is not measurable.`,
        ["PITCH_LOCATION"],
      );
    if (b.gap === "ballOutOfFrame")
      warn(
        "BALL_OUT_OF_FRAME",
        `Ball ${d.index}: the ball left the picture before bouncing. Keep the whole pitch in view.`,
        ["PITCH_LOCATION"],
      );
    if (b.gap === "tooUncertain")
      warn(
        "STUMPS_NOT_VISIBLE",
        `Ball ${d.index}: calibration uncertainty is too wide to report length. Raise the phone and tap both sets of stumps clearly.`,
        ["PITCH_LOCATION"],
      );
    if (!d.ball?.speedKph)
      warn(
        "SPEED_NOT_MEASURABLE",
        `Ball ${d.index}: ${b.speedGap ? gapText[b.speedGap] : "the bounce fell outside the delivery window"}.`,
        ["BALL_SPEED"],
      );
  }
  const speedMeasured = result.deliveries.some((d) => d.ball?.speedKph),
    lengthMeasured = result.deliveries.some((d) => d.ball?.lengthM);
  if (speedMeasured) result.engine.capabilities.push("BALL_SPEED");
  if (lengthMeasured || speedMeasured)
    result.warnings = result.warnings.map((w) =>
      w.code !== "BALL_NOT_DETECTED"
        ? w
        : {
            code: "BALL_NOT_DETECTED",
            message: `On-device analysis (beta) measures ${lengthMeasured ? "pitch length" : ""}${lengthMeasured && speedMeasured ? " and " : ""}${speedMeasured ? "speed with an uncertainty range" : ""}. Line remains not measurable.`,
            affects: speedMeasured
              ? ["PITCH_LOCATION"]
              : ["PITCH_LOCATION", "BALL_SPEED"],
          },
    );
  if (!result.deliveries.length) return result;
  delete result.failure;
  result.overallConfidence = round(
    mean(result.deliveries.map((d) => d.overallConfidence)),
  );
  const metrics: EngineMetric[] = (result.metrics ?? []).map((m) => ({
      ...m,
      evidenceDeliveryIds: m.evidenceDeliveryIds.flatMap(
        (id) => ids.get(id) ?? [],
      ),
    })),
    tracked = result.deliveries.filter((d) => d.timing.release !== undefined);
  for (const [field, prefix, unit, precision] of [
    ["lengthM", "ball_length", "m", 100],
    ["speedKph", "ball_speed", "km/h", 10],
  ] as const) {
    const values = tracked.flatMap((d) =>
      d.ball?.[field] ? [{ id: d.id, value: d.ball[field]! }] : [],
    );
    if (values.length)
      metrics.push({
        id: `${prefix}_${field === "speedKph" ? "kph" : "m"}_median`,
        value: round(median(values.map((v) => v.value.value)), precision),
        unit,
        sampleSize: values.length,
        confidence: round(mean(values.map((v) => v.value.confidence))),
        evidenceDeliveryIds: values.map((v) => v.id),
      });
    if (tracked.length && (field === "lengthM" || values.length))
      metrics.push({
        id: `${prefix}_measured_share`,
        value: round(values.length / tracked.length),
        unit: "share",
        sampleSize: tracked.length,
        confidence: round(mean(tracked.map((d) => d.overallConfidence))),
        evidenceDeliveryIds: tracked.map((d) => d.id),
      });
  }
  if (metrics.length) result.metrics = metrics;
  const n = result.deliveries.length;
  if (n < 12)
    warn(
      "INSUFFICIENT_DELIVERIES",
      `Only ${n} deliveries were found. Patterns need at least 12: record a longer session.`,
      [],
    );
  result.status =
    n < 12
      ? "INSUFFICIENT_DATA"
      : result.overallConfidence < 0.45
        ? "LOW_CONFIDENCE"
        : "PARTIALLY_ANALYZED";
  return result;
}

export interface BallPlan {
  /** Half-open interval in real seconds. Saved segment boundaries are converted from file seconds. */
  start: number;
  end: number;
  prepared: BallPrepared;
}
export function prepareBallPlans(
  request: BallRequest,
  metadata: BallMetadata,
): BallPlan[] {
  const factor = request.slowMotionFactor;
  if (
    !Number.isFinite(factor) ||
    factor < 1 ||
    factor > 16 ||
    !Number.isFinite(metadata.durationSeconds) ||
    metadata.durationSeconds <= 0
  )
    throw Error("Invalid calibration segment timing");
  const duration = metadata.durationSeconds / factor,
    segments = request.calibrationSegments;
  if (!segments?.length)
    return [
      {
        start: 0,
        end: duration,
        prepared: prepareBallAnalysis(request, metadata),
      },
    ];
  // Reject ambiguous histories rather than sorting them and applying taps to the wrong interval.
  if (
    segments.length > 10000 ||
    segments.some(
      (s, i) =>
        !s ||
        !Number.isFinite(s.start) ||
        s.start < 0 ||
        (i > 0 && s.start < segments[i - 1].start),
    )
  )
    throw Error("Invalid calibration segment history");
  const plans: BallPlan[] = [];
  if (segments[0].start > 0)
    plans.push({
      start: 0,
      end: Math.min(duration, segments[0].start / factor),
      prepared: { skipped: "cameraMoved", fps: metadata.fps * factor },
    });
  for (let i = 0; i < segments.length; i++) {
    const segment = segments[i],
      start = segment.start / factor,
      end = Math.min(
        duration,
        (segments[i + 1]?.start ?? metadata.durationSeconds) / factor,
      );
    if (start >= duration) break;
    if (end <= start) continue;
    const prepared = segment.calibration
      ? prepareBallAnalysis(
          {
            ...request,
            calibration: segment.calibration,
            calibrationSegments: [{ ...segment, start: 0 }],
          },
          metadata,
        )
      : { skipped: "cameraMoved" as const, fps: metadata.fps * factor };
    plans.push({ start, end, prepared });
  }
  return plans;
}
/** Compatibility for a single stationary calibration. Use plans for recordings with motion history. */
export function finishBallAnalysis(
  output: BallOutput | null,
  prepared: BallPrepared,
  poseResult: AnalysisResult,
  request: BallRequest,
): AnalysisResult {
  return combineBallAnalysis(output, prepared, poseResult, request);
}
export function finishSegmentedBallAnalysis(
  parts: { plan: BallPlan; output: BallOutput | null }[],
  poseResult: AnalysisResult,
  request: BallRequest,
): AnalysisResult {
  if (!parts.length) throw Error("Missing calibration segment plans");
  const measured: MeasuredBall[] = [],
    gaps: BallPlan[] = [];
  let base: {
    output: BallOutput;
    prepared: Extract<BallPrepared, { calibration: PitchCalibration }>;
  } | null = null;
  for (const { plan, output } of parts) {
    if ("skipped" in plan.prepared) {
      gaps.push(plan);
      continue;
    }
    if (!output) throw Error("Ball output missing for calibrated segment");
    validateOutput(output, plan.prepared, request);
    if (
      base &&
      (output.durationSeconds !== base.output.durationSeconds ||
        output.width !== base.output.width ||
        output.height !== base.output.height ||
        output.videoFPS !== base.output.videoFPS)
    )
      throw Error("Ball segment metadata changed");
    base ??= { output, prepared: plan.prepared };
    for (const ball of output.tracks) {
      const release = ball.points[0].time;
      if (release < plan.start || release >= plan.end) continue;
      if (measured.some((b) => Math.abs(b.ball.points[0].time - release) < 0.5))
        continue;
      // A boundary invalidates the old camera model. Retain the detected delivery as a gap,
      // but never fit its later points using either side's calibration.
      if (ball.points[ball.points.length - 1].time >= plan.end) {
        const points = ball.points.filter((p) => p.time < plan.end);
        measured.push({
          ball: {
            points,
            extendedCount: Math.min(ball.extendedCount, points.length),
            bounce: null,
            noBounce: "notSeen",
          },
          trackConfidence: round(Math.min(0.75, points.length / 60)),
          speedGap: "phoneMoved",
        });
      } else
        measured.push(
          measureBall(
            ball,
            plan.prepared.calibration,
            plan.prepared.fps,
            request,
          ),
        );
    }
  }
  measured.sort((a, b) => a.ball.points[0].time - b.ball.points[0].time);
  const result = base
    ? combineBallAnalysis(
        { ...base.output, tracks: measured.map((m) => m.ball) },
        base.prepared,
        poseResult,
        request,
        measured,
      )
    : combineBallAnalysis(null, parts[0].plan.prepared, poseResult, request);
  for (const gap of gaps) {
    const why =
      "skipped" in gap.prepared ? gap.prepared.skipped : "cameraMoved";
    if (
      why !== "cameraMoved" &&
      why !== "calibrationFailed" &&
      why !== "noCalibration"
    )
      continue;
    const start = round(gap.start * request.slowMotionFactor, 1000),
      end = round(gap.end * request.slowMotionFactor, 1000);
    const message = `From ${start}s to ${end}s in the video, ${why === "calibrationFailed" ? "the saved pitch taps could not be calibrated" : "the phone had moved or had not yet been calibrated"}. No ball length or speed was measured in this interval.`;
    result.warnings.push({
      code: "CAMERA_MOVING",
      message,
      affects: ["PITCH_LOCATION", "BALL_SPEED"],
    });
  }
  return result;
}
