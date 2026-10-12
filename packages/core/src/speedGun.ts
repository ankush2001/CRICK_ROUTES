import type { AnalysisResult, Delivery } from "./analysis/contract.generated";
export type SpeedGap =
  | "bounceNotFound"
  | "ballOutOfFrame"
  | "tooFewFrames"
  | "fitFailed"
  | "rangeTooWide"
  | "noCalibration"
  | "calibrationFailed"
  | "lowFPS"
  | "ballNotFound"
  | "phoneMoved"
  | "notMeasured";
export interface SpeedEstimate {
  kph: number;
  lowKph: number;
  highKph: number;
}
export interface LiveSpeedBall {
  number: number;
  release: number;
  bounce?: number | null;
  speedKph?: number | null;
  speedLowKph?: number | null;
  speedHighKph?: number | null;
  speedConfidence?: number | null;
  speedGap?: SpeedGap | null;
  lengthZone?: string | null;
  publishedAt?: number;
  segment?: number;
}
export type SpeedCheck =
  "live" | "confirmed" | "updated" | "afterRecording" | "notConfirmed";
export interface SpellBall {
  id: string;
  number: number;
  liveNumber: number | null;
  speed: SpeedEstimate | null;
  liveSpeed: SpeedEstimate | null;
  confidence: number | null;
  gap: SpeedGap | null;
  check: SpeedCheck;
}
export interface SpeedSpell {
  recordedAt: string;
  bowlerName?: string;
  bowlerPlayerId?: string;
  bowlerId?: string;
  ballType?: "LEATHER" | "TENNIS";
  balls: SpellBall[];
  isReconciled: boolean;
  skippedLive: number;
  sourceSessionId?: string;
}
export type SpellOptions = Omit<
  SpeedSpell,
  "balls" | "isReconciled" | "skippedLive"
> & { skippedLive?: number };
export const SPEED_CONFIDENCE_CAP = 0.75;
export function speedEstimate(
  kph: unknown,
  low: unknown,
  high: unknown,
): SpeedEstimate | null {
  if (
    typeof kph !== "number" ||
    typeof low !== "number" ||
    typeof high !== "number" ||
    ![kph, low, high].every(Number.isFinite) ||
    kph <= 0 ||
    low < 0 ||
    low > kph ||
    high < kph
  )
    return null;
  return { kph, lowKph: low, highKph: high };
}
const estimate = (b: LiveSpeedBall) =>
  speedEstimate(b.speedKph, b.speedLowKph, b.speedHighKph);
const cap = (c: number | null | undefined) =>
  typeof c === "number" && Number.isFinite(c)
    ? Math.min(SPEED_CONFIDENCE_CAP, Math.max(0, c))
    : null;
const round = (v: number) => Math.round(v * 10) / 10;
const median = (values: number[]) => {
  const a = [...values].sort((a, b) => a - b);
  return a.length % 2
    ? a[Math.floor(a.length / 2)]
    : (a[a.length / 2 - 1] + a[a.length / 2]) / 2;
};
export const speedText = (s: SpeedEstimate) =>
  `≈ ${Math.round(s.kph)} km/h · ${Math.round(s.lowKph)}–${Math.round(s.highKph)}`;
export const speedSpoken = (s: SpeedEstimate) =>
  `About ${Math.round(s.kph)} kilometres per hour, likely between ${Math.round(s.lowKph)} and ${Math.round(s.highKph)}`;
export function compareSpeeds(a: SpeedEstimate, b: SpeedEstimate) {
  return a.lowKph > b.highKph
    ? "clearlyFaster"
    : a.highKph < b.lowKph
      ? "clearlySlower"
      : "noClearDifference";
}
export const speedGapText: Record<SpeedGap, string> = {
  bounceNotFound: "bounce not seen",
  ballOutOfFrame: "ball left the picture",
  tooFewFrames: "too few frames",
  fitFailed: "flight not clear",
  rangeTooWide: "range too wide",
  noCalibration: "not calibrated",
  calibrationFailed: "calibration did not fit",
  lowFPS: "frame rate too low",
  ballNotFound: "ball not seen",
  phoneMoved: "phone moved",
  notMeasured: "not measured",
};
export const speedGapFix: Record<SpeedGap, string> = {
  bounceNotFound: "Raise the phone so the bounce stays in view.",
  ballOutOfFrame: "Keep the complete flight and bounce in the picture.",
  tooFewFrames: "Use a supported high frame rate and improve the lighting.",
  fitFailed: "Keep the camera steady with an uncluttered background.",
  rangeTooWide: "Check the calibration points at both ends of the pitch.",
  noCalibration: "Calibrate both sets of stumps before analysis.",
  calibrationFailed: "Retap the visible stumps at both ends.",
  lowFPS: "Use supported 120 fps or higher capture.",
  ballNotFound: "Keep the ball visible from release through the bounce.",
  phoneMoved: "Recalibrate after moving the camera.",
  notMeasured: "Keep the ball in view through the bounce.",
};
function safeLive(results: LiveSpeedBall[]) {
  const ids = new Set<number>();
  return results
    .filter(
      (b) =>
        Number.isInteger(b.number) &&
        b.number > 0 &&
        Number.isFinite(b.release) &&
        b.release >= 0,
    )
    .sort((a, b) => a.number - b.number)
    .filter((b) => {
      if (ids.has(b.number)) return false;
      ids.add(b.number);
      return true;
    });
}
export function liveSpell(
  results: LiveSpeedBall[],
  options: SpellOptions,
): SpeedSpell {
  return {
    ...options,
    skippedLive: Math.max(0, Math.floor(options.skippedLive ?? 0)),
    isReconciled: false,
    balls: safeLive(results).map((b) => {
      const speed = estimate(b);
      return {
        id: `live-${b.number}`,
        number: b.number,
        liveNumber: b.number,
        speed,
        liveSpeed: null,
        confidence: cap(b.speedConfidence),
        gap: speed ? null : (b.speedGap ?? "notMeasured"),
        check: "live",
      };
    }),
  };
}
export interface SpeedStat {
  speed: SpeedEstimate;
  sampleSize: number;
  ball: number | null;
  confidence: number;
  level: "LOW" | "MEDIUM";
}
export function spellStats(spell: SpeedSpell) {
  const counted = spell.balls.filter((b) => b.check !== "notConfirmed"),
    measured = counted.filter(
      (b): b is SpellBall & { speed: SpeedEstimate } => b.speed !== null,
    );
  let typical: SpeedStat | null = null,
    fastest: SpeedStat | null = null;
  if (measured.length) {
    const k = median(measured.map((b) => b.speed.kph)),
      half = median(
        measured.map((b) => (b.speed.highKph - b.speed.lowKph) / 2),
      ),
      c =
        measured.reduce((s, b) => s + (cap(b.confidence) ?? 0), 0) /
        measured.length;
    typical = {
      speed: {
        kph: round(k),
        lowKph: round(Math.max(0, k - half)),
        highKph: round(k + half),
      },
      sampleSize: measured.length,
      ball: null,
      confidence: c,
      level: measured.length >= 10 && c >= 0.65 ? "MEDIUM" : "LOW",
    };
    const f = measured.reduce((a, b) => (b.speed.kph > a.speed.kph ? b : a));
    fastest = {
      speed: f.speed,
      sampleSize: measured.length,
      ball: f.number,
      confidence: cap(f.confidence) ?? 0,
      level: "LOW",
    };
  }
  const gaps: Partial<Record<SpeedGap, number[]>> = {};
  for (const b of counted)
    if (!b.speed) (gaps[b.gap ?? "notMeasured"] ??= []).push(b.number);
  return {
    ballCount: counted.length + (spell.isReconciled ? 0 : spell.skippedLive),
    measuredCount: measured.length,
    median: typical,
    fastest,
    gaps,
    notConfirmed: spell.balls.filter((b) => b.check === "notConfirmed").length,
  };
}
export function speedHUD(results: LiveSpeedBall[], skipped = 0) {
  const spell = liveSpell(results, { recordedAt: "", skippedLive: skipped }),
    stats = spellStats(spell),
    latest = spell.balls.at(-1),
    trend = spell.balls.slice(-6),
    measured = trend.filter(
      (b): b is SpellBall & { speed: SpeedEstimate } => !!b.speed,
    );
  let trendText: string | null = null;
  if (measured.length > 1) {
    const a = measured.at(-1)!,
      b = measured[0],
      comparison = compareSpeeds(a.speed, b.speed);
    trendText =
      comparison === "clearlyFaster"
        ? `Ball ${a.number} clearly faster than ball ${b.number}`
        : comparison === "clearlySlower"
          ? `Ball ${a.number} clearly slower than ball ${b.number}`
          : `No clear change over the last ${trend.length} balls`;
  }
  return {
    latest,
    stats,
    trend,
    trendText,
    headline: latest?.speed
      ? `${speedText(latest.speed)} · Beta`
      : "Not measured",
    overText: stats.ballCount
      ? `Over ${Math.floor((stats.ballCount - 1) / 6) + 1} · ball ${((stats.ballCount - 1) % 6) + 1}`
      : null,
  };
}
export function speedCallout(
  ball: LiveSpeedBall,
  style: "full" | "short" = "full",
) {
  const s = estimate(ball);
  if (s)
    return style === "short"
      ? `About ${Math.round(s.kph)}.`
      : `Ball ${ball.number}: about ${Math.round(s.kph)}, between ${Math.round(s.lowKph)} and ${Math.round(s.highKph)}.`;
  const why = `not measured: ${speedGapText[ball.speedGap ?? "notMeasured"]}.`;
  return style === "full"
    ? `Ball ${ball.number}: ${why}`
    : why[0].toUpperCase() + why.slice(1);
}
function deliverySpeed(d: Delivery) {
  const s = d.ball?.speedKph,
    r = d.ball?.speedRangeKph;
  if (!s || !r || !["MEASURED", "ESTIMATED"].includes(s.source)) return null;
  return speedEstimate(s.value, r[0], r[1]);
}
function gapFor(d: Delivery, r: AnalysisResult): SpeedGap {
  const relevant = r.warnings.filter((w) => {
    const prefix = w.message.split(":")[0];
    const ids = /^balls?\s/i.test(prefix)
      ? (prefix.match(/\d+/g)?.map(Number) ?? [])
      : [];
    return ids.length === 0 || ids.includes(d.index);
  });
  const codes = new Set(relevant.map((w) => w.code));
  if (codes.has("NO_CALIBRATION")) return "noCalibration";
  if (codes.has("LOW_FPS")) return "lowFPS";
  if (codes.has("CAMERA_MOVING")) return "phoneMoved";
  if (codes.has("STUMPS_NOT_VISIBLE")) return "calibrationFailed";
  if (codes.has("BOUNCE_NOT_FOUND")) return "bounceNotFound";
  if (codes.has("BALL_OUT_OF_FRAME")) return "ballOutOfFrame";
  const message = relevant.map((w) => w.message.toLowerCase()).join(" ");
  if (message.includes("too few frames")) return "tooFewFrames";
  if (message.includes("range") && message.includes("too wide"))
    return "rangeTooWide";
  if (message.includes("couldn't be fitted") || message.includes("fit failed"))
    return "fitFailed";
  if (message.includes("no bounce")) return "bounceNotFound";
  return d.timing.release == null ? "ballNotFound" : "notMeasured";
}
export function reconcileSpell(
  live: LiveSpeedBall[],
  result: AnalysisResult,
  options: SpellOptions,
): SpeedSpell | null {
  if (
    result.engine.isSimulated ||
    ![
      "COMPLETED",
      "PARTIALLY_ANALYZED",
      "LOW_CONFIDENCE",
      "INSUFFICIENT_DATA",
    ].includes(result.status)
  )
    return null;
  if (result.context.bowlers.length > 1 && !options.bowlerId)
    throw new Error("Choose one bowler for this spell.");
  const bowlerId = options.bowlerId ?? result.context.bowlers[0]?.id;
  const deliveries = result.deliveries
    .filter(
      (d) =>
        d.reviewState !== "REJECTED" &&
        (d.bowlerId === bowlerId ||
          (d.bowlerId == null && result.context.bowlers.length <= 1)),
    )
    .sort((a, b) => a.index - b.index);
  if (
    !deliveries.some((d) => deliverySpeed(d)) &&
    result.input.cameraPosition !== "BEHIND_BOWLER"
  )
    return null;
  const matches = new Map<string, LiveSpeedBall>(),
    unmatched: LiveSpeedBall[] = [];
  for (const b of safeLive(live).sort((a, b) => a.release - b.release)) {
    const d = deliveries
      .filter(
        (d) =>
          !matches.has(d.id) &&
          d.timing.release != null &&
          Math.abs(d.timing.release - b.release) <= 0.25,
      )
      .sort(
        (a, c) =>
          Math.abs(a.timing.release! - b.release) -
          Math.abs(c.timing.release! - b.release),
      )[0];
    if (d) matches.set(d.id, b);
    else unmatched.push(b);
  }
  const balls: SpellBall[] = deliveries.map((d) => {
    const b = matches.get(d.id),
      speed = deliverySpeed(d),
      prior = b ? estimate(b) : null,
      changed = b
        ? !!speed !== !!prior ||
          (!!speed &&
            !!prior &&
            (speed.kph < prior.lowKph || speed.kph > prior.highKph))
        : false;
    return {
      id: d.id,
      number: d.index,
      liveNumber: b?.number ?? null,
      speed,
      liveSpeed: changed ? prior : null,
      confidence: cap(d.ball?.speedKph?.confidence),
      gap: speed ? null : gapFor(d, result),
      check: !b ? "afterRecording" : changed ? "updated" : "confirmed",
    };
  });
  balls.push(
    ...liveSpell(unmatched, options).balls.map((b) => ({
      ...b,
      check: "notConfirmed" as const,
    })),
  );
  return {
    ...options,
    bowlerId,
    bowlerName:
      options.bowlerName ??
      result.context.bowlers.find((b) => b.id === bowlerId)?.name,
    sourceSessionId: result.sessionId,
    balls,
    isReconciled: true,
    skippedLive: Math.max(0, Math.floor(options.skippedLive ?? 0)),
  };
}
