import type { AnalysisResult, Delivery } from "./contract.generated";
import { classifyPitch } from "../zones";
import {
  metricsConfig as config,
  confidenceLevel,
  fill,
  intent,
  type MetricDefinition,
  type Scope,
} from "./config";
export interface Metric {
  id: string;
  title: string;
  status:
    "measured" | "notMeasurable" | "insufficientSample" | "insufficientSession";
  score: number | null;
  sampleSize: number;
  need: number;
  missing: string[];
  drillIds: string[];
  evidenceIds?: string[];
  sampleIds?: string[];
  confidence?: "LOW" | "MEDIUM" | "HIGH";
  meanConfidence?: number;
  excludedCount?: number;
  observation?: string;
  howCalculated?: string;
  distribution?: {
    direction: string;
    count: number;
    percent: number;
    labelledRuns: number | null;
  }[];
}
type Measured<T> =
  { value: T; confidence: number; source: string } | null | undefined;
interface Sample {
  id: string;
  success: boolean;
  confidence: number;
  direction?: string;
  decision?: "leave" | "play";
  runs?: number;
}
export const zoneFor = (d: Delivery, r: AnalysisResult) =>
  d.ball?.pitch
    ? classifyPitch(
        d.ball.pitch.value.x,
        d.ball.pitch.value.y,
        r.context.bowlers.find((b) => b.id === d.bowlerId)?.type,
      )
    : null;
const contains = (
  scope: Scope | undefined,
  z: { line: string; length: string },
) =>
  !!scope &&
  (!scope.length || scope.length.includes(z.length)) &&
  (!scope.line || scope.line.includes(z.line));
function classify(
  d: Delivery,
  r: AnalysisResult,
  def: MetricDefinition,
  minC: number,
): { sample?: Sample; missing?: string[] } {
  const p = def.params,
    missing = new Set<string>();
  let confidence = 1;
  function read<T>(m: Measured<T>, key: string): T | undefined {
    if (!m || m.confidence < minC || m.value === "UNKNOWN") {
      missing.add(key);
      return undefined;
    }
    confidence = Math.min(confidence, m.confidence);
    return m.value;
  }
  function zone() {
    const value = read(d.ball?.pitch, "pitchLocation");
    return value ? zoneFor(d, r) : null;
  }
  function shot() {
    const i = intent(read(d.shot?.type, "shotType"));
    if (!i) missing.add("shotType");
    return i;
  }
  let success = false,
    direction: string | undefined,
    decision: "leave" | "play" | undefined;
  switch (def.kind) {
    case "LENGTH_MATCHED_MOVEMENT": {
      const z = zone(),
        rule = z
          ? p.lengthMovements?.find((v) => v.lengths.includes(z.length))
          : null;
      if (z && !rule) return {};
      const movement = read(d.movement?.initial, "initialMovement");
      success = !!movement && !!rule?.movements.includes(movement);
      break;
    }
    case "SHARE_AT_OR_ABOVE": {
      if (p.threshold === undefined) return {};
      const key = p.measure === "HEAD_STABILITY" ? "headStability" : "balance";
      const v = read(
        key === "headStability"
          ? d.movement?.headStability
          : d.movement?.balanceAtContact,
        key,
      );
      success = v !== undefined && v >= p.threshold;
      break;
    }
    case "CONTACT_SUCCESS": {
      const i = shot();
      if (i && p.intents && !p.intents.includes(i)) return {};
      const quality = read(d.contact?.quality, "contactQuality"),
        timing = p.successTimings
          ? read(d.contact?.timing, "contactTiming")
          : undefined;
      success =
        !!quality &&
        !!p.successQualities?.includes(quality) &&
        (!p.successTimings || (!!timing && p.successTimings.includes(timing)));
      break;
    }
    case "SHOT_SELECTION": {
      const z = zone();
      if (z) {
        if (contains(p.leaveScope, z)) decision = "leave";
        else if (contains(p.playScope, z)) decision = "play";
        else return {};
      }
      const i = shot();
      success = decision === "leave" ? i === "LEAVE" : !!i && i !== "LEAVE";
      break;
    }
    case "DIRECTION_DISTRIBUTION": {
      const i = shot();
      if (i && p.intents && !p.intents.includes(i)) return {};
      const value = read(d.shot?.directionDeg, "shotDirection");
      if (value !== undefined)
        direction =
          Math.abs(value) <= (p.straightHalfWidthDeg ?? 20)
            ? "straight"
            : value > 0
              ? "off"
              : "leg";
      success = true;
      break;
    }
    default:
      return {};
  }
  if (missing.size) return { missing: [...missing] };
  return {
    sample: {
      id: d.id,
      success,
      confidence,
      direction,
      decision,
      runs:
        p.includeLabelledRuns && d.outcome?.runs?.source === "USER_LABELED"
          ? d.outcome.runs.value
          : undefined,
    },
  };
}
export function evaluateMetrics(r: AnalysisResult): Metric[] {
  const usable = r.deliveries.filter((d) => d.reviewState !== "REJECTED");
  return config.metrics.map((def) => {
    const base: Metric = {
      id: def.id,
      title: def.title,
      status: "insufficientSession",
      score: null,
      sampleSize: usable.length,
      need: config.sessionMinimumDeliveries,
      missing: [],
      drillIds: def.drillIds,
    };
    if (usable.length < config.sessionMinimumDeliveries) return base;
    const minC = def.minConfidence ?? config.defaultMinConfidence,
      need = def.minSamples ?? config.defaultMinSamples,
      samples: Sample[] = [],
      missing = new Set<string>();
    let excluded = 0;
    for (const d of usable) {
      const v = classify(d, r, def, minC);
      if (v.sample) samples.push(v.sample);
      if (v.missing) {
        v.missing.forEach((k) => missing.add(k));
        excluded++;
      }
    }
    const n = samples.length;
    if (n < need)
      return {
        ...base,
        status:
          n === 0 && missing.size ? "notMeasurable" : "insufficientSample",
        sampleSize: n,
        need,
        missing: [...missing],
      };
    const hits = samples.filter((s) => s.success),
      score = Math.round((hits.length / n) * 100),
      mean = samples.reduce((sum, s) => sum + s.confidence, 0) / n;
    const values: Record<string, string | number> = {
      n,
      hits: hits.length,
      misses: n - hits.length,
      score,
      excluded,
      minConfidence: Math.round(minC * 100),
      threshold: (def.params.threshold ?? 0).toFixed(2),
    };
    let observationKey =
      score >= config.scoreBands.strong
        ? "strong"
        : score >= config.scoreBands.steady
          ? "steady"
          : "focus";
    let distribution: Metric["distribution"];
    let evidence = samples.filter((s) => !s.success).map((s) => s.id);
    if (def.kind === "DIRECTION_DISTRIBUTION") {
      const counts = ["off", "straight", "leg"].map((direction) =>
          samples.filter((s) => s.direction === direction),
        ),
        exact = counts.map((c) => (c.length / n) * 100),
        percent = exact.map(Math.floor);
      const order = exact
        .map((v, i) => ({ i, f: v - percent[i] }))
        .sort((a, b) => b.f - a.f || a.i - b.i);
      for (const { i } of order.slice(
        0,
        100 - percent.reduce((a, b) => a + b, 0),
      ))
        percent[i]++;
      distribution = ["off", "straight", "leg"].map((direction, i) => {
        const labelled = counts[i].filter((s) => s.runs !== undefined);
        values[direction] = percent[i];
        values[`${direction}N`] = counts[i].length;
        return {
          direction,
          count: counts[i].length,
          percent: percent[i],
          labelledRuns: labelled.length
            ? labelled.reduce((n, s) => n + s.runs!, 0)
            : null,
        };
      });
      const top = distribution.reduce((a, b) => (b.count > a.count ? b : a));
      values.topZone = {
        off: "to the off side",
        straight: "straight",
        leg: "to the leg side",
      }[top.direction]!;
      values.topShare = top.percent;
      values.straightDeg = def.params.straightHalfWidthDeg ?? 20;
      observationKey =
        top.count / n >= (def.params.concentratedShare ?? 0.6)
          ? "concentrated"
          : "balanced";
      evidence = samples.map((s) => s.id);
    }
    if (def.kind === "SHOT_SELECTION") {
      const leave = samples.filter((s) => s.decision === "leave"),
        play = samples.filter((s) => s.decision === "play");
      values.leaves = leave.filter((s) => s.success).length;
      values.leaveN = leave.length;
      values.plays = play.filter((s) => s.success).length;
      values.playN = play.length;
      values.breakdown = [
        leave.length ? fill(def.copy.parts?.leave ?? "", values) : "",
        play.length ? fill(def.copy.parts?.play ?? "", values) : "",
      ]
        .filter(Boolean)
        .join(" and ");
    }
    let suffix = "";
    if (def.params.includeLabelledRuns) {
      const labelled = samples.filter((s) => s.runs !== undefined);
      values.runsBalls = labelled.length;
      values.runs = labelled.reduce((n, s) => n + s.runs!, 0);
      suffix = labelled.length
        ? fill(def.copy.runsNote ?? "", values)
        : (def.copy.runsMissingNote ?? "");
    }
    return {
      ...base,
      status: "measured",
      score: distribution ? null : score,
      sampleSize: n,
      need,
      missing: [],
      meanConfidence: mean,
      confidence: confidenceLevel(n, mean),
      excludedCount: excluded,
      sampleIds: samples.map((s) => s.id),
      evidenceIds: evidence.length ? evidence : samples.map((s) => s.id),
      distribution,
      howCalculated: fill(
        def.copy.howCalculated + (excluded ? config.excludedNote : ""),
        values,
      ),
      observation:
        fill(def.copy.observation[observationKey] ?? "", values) + suffix,
    };
  });
}
