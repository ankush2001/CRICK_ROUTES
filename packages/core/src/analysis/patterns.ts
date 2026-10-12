import type { AnalysisResult, Delivery } from "./contract.generated";
import { zoneFor } from "./metrics";
import {
  patternsConfig as config,
  drills,
  confidenceLevel,
  fill,
  intent,
  type PatternDefinition,
} from "./config";
interface Check {
  missing: string[];
  confidence: number;
  yes: boolean;
}
function check(
  d: Delivery,
  r: AnalysisResult,
  rule: PatternDefinition,
  scope: boolean,
): Check {
  const missing: string[] = [];
  let confidence = 1,
    yes = true;
  function read<T>(
    m: { value: T; confidence: number } | null | undefined,
    key: string,
    test: (v: T) => boolean,
  ) {
    if (!m || m.confidence < rule.minConfidence) {
      missing.push(key);
      return;
    }
    confidence = Math.min(confidence, m.confidence);
    yes = yes && test(m.value);
  }
  if (scope) {
    const s = rule.scope;
    if (s.length || s.line)
      read(d.ball?.pitch, "pitchLocation", () => {
        const z = zoneFor(d, r);
        return (
          !!z &&
          (!s.length || s.length.includes(z.length)) &&
          (!s.line || s.line.includes(z.line))
        );
      });
    if (s.intent)
      read(d.shot?.type, "shotType", (v) => {
        const i = intent(v);
        if (!i) {
          missing.push("shotType");
          return true;
        }
        return s.intent!.includes(i);
      });
    if (s.bowlerTypes) {
      const b = r.context.bowlers.find((b) => b.id === d.bowlerId);
      if (!b) missing.push("bowlerInfo");
      else yes = yes && s.bowlerTypes.includes(b.type);
    }
    if (!yes) missing.length = 0;
  } else {
    const s = rule.signal;
    if (s.contactTiming)
      read(d.contact?.timing, "contactTiming", (v) =>
        s.contactTiming!.includes(v),
      );
    if (s.contactQuality)
      read(d.contact?.quality, "contactQuality", (v) =>
        s.contactQuality!.includes(v),
      );
    if (s.initialMovement)
      read(d.movement?.initial, "initialMovement", (v) =>
        s.initialMovement!.includes(v),
      );
    if (s.shotIntent)
      read(
        d.shot?.type,
        "shotType",
        (v) => !!intent(v) && s.shotIntent!.includes(intent(v)!),
      );
    if (s.headStabilityBelow !== undefined)
      read(
        d.movement?.headStability,
        "headStability",
        (v) => v < s.headStabilityBelow!,
      );
    if (s.balanceBelow !== undefined)
      read(d.movement?.balanceAtContact, "balance", (v) => v < s.balanceBelow!);
  }
  return { missing, confidence, yes };
}
export function evaluatePatterns(r: AnalysisResult) {
  const usable = r.deliveries.filter((d) => d.reviewState !== "REJECTED");
  return config.rules.map((rule) => {
    const sample: { id: string; hit: boolean; c: number }[] = [],
      missing = new Set<string>();
    let baselineN = 0,
      baselineHits = 0;
    for (const d of usable) {
      const scope = check(d, r, rule, true),
        signal = check(d, r, rule, false);
      if (scope.missing.length) scope.missing.forEach((m) => missing.add(m));
      else if (signal.missing.length)
        signal.missing.forEach((m) => missing.add(m));
      else if (scope.yes)
        sample.push({
          id: d.id,
          hit: signal.yes,
          c: Math.min(scope.confidence, signal.confidence),
        });
      else {
        baselineN++;
        if (signal.yes) baselineHits++;
      }
    }
    const n = sample.length,
      hits = sample.filter((s) => s.hit),
      rate = n ? hits.length / n : 0,
      baselineRate =
        baselineN >= rule.minSamples ? baselineHits / baselineN : null,
      mean = n ? sample.reduce((n, s) => n + s.c, 0) / n : 0;
    const status =
      usable.length < config.sessionMinimumDeliveries
        ? "insufficientSession"
        : n === 0 && missing.size
          ? "notMeasurable"
          : n < rule.minSamples
            ? "insufficientSample"
            : rate >= rule.minRate &&
                (rule.minLiftOverBaseline <= 0 ||
                  (baselineRate !== null &&
                    rate - baselineRate >= rule.minLiftOverBaseline))
              ? "detected"
              : "notDetected";
    return {
      id: rule.id,
      title: rule.title,
      kind: rule.kind,
      status,
      sampleSize: n,
      need: rule.minSamples,
      missing: [...missing],
      rate,
      baselineRate,
      confidence: confidenceLevel(n, mean),
      sampleIds: sample.map((s) => s.id),
      evidenceIds: hits.map((s) => s.id),
      observation: fill(rule.copy.observation, {
        n,
        hits: hits.length,
        rate: Math.round(rate * 100),
        baseline: baselineRate === null ? "—" : Math.round(baselineRate * 100),
      }),
      interpretation: rule.copy.interpretation,
      impact: rule.copy.impact,
      recommendation: rule.copy.recommendation,
      drill: drills.find((d) => d.id === rule.drillId),
    };
  });
}
