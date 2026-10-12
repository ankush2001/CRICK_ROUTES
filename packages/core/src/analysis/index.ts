import { validateContract } from "../contracts";
import type { AnalysisResult, Delivery } from "./contract.generated";
import { evaluatePatterns } from "./patterns";
import { evaluateMetrics } from "./metrics";
import { metricsConfig, drills } from "./config";
export type { AnalysisResult, Delivery } from "./contract.generated";
export { drills };
export function decodeAnalysis(input: unknown): AnalysisResult {
  const v = validateContract("analysis", input);
  if (!v.valid)
    throw new Error(
      "This analysis file is invalid or uses an unsupported version.",
    );
  return JSON.parse(JSON.stringify(input));
}
export function evaluateAnalysis(r: AnalysisResult) {
  return {
    metrics: evaluateMetrics(r),
    patterns: evaluatePatterns(r),
    usableDeliveries: r.deliveries.filter((d) => d.reviewState !== "REJECTED")
      .length,
    isSimulated: r.engine.isSimulated,
    warnings: r.warnings,
  };
}
type Shot = NonNullable<Delivery["shot"]>["type"];
type Quality = NonNullable<Delivery["contact"]>["quality"];
export type ReviewAction =
  | { type: "reject" | "confirm" }
  | {
      type: "correct";
      shotType?: NonNullable<Shot>["value"];
      contactQuality?: NonNullable<Quality>["value"];
      runs?: number;
    };
export function reviewDelivery(
  result: AnalysisResult,
  id: string,
  action: ReviewAction,
): AnalysisResult {
  const next = JSON.parse(JSON.stringify(result)) as AnalysisResult,
    d = next.deliveries.find((d) => d.id === id);
  if (!d) return next;
  if (action.type === "reject") {
    d.reviewState = "REJECTED";
    return next;
  }
  const label = <T>(value: T) => ({
    value,
    confidence: 1,
    source: "USER_LABELED" as const,
  });
  if (d.shot?.type) d.shot.type = label(d.shot.type.value);
  if (d.contact?.quality) d.contact.quality = label(d.contact.quality.value);
  if (d.outcome?.runs) d.outcome.runs = label(d.outcome.runs.value);
  if (d.outcome?.dismissal)
    d.outcome.dismissal = label(d.outcome.dismissal.value);
  let changed = false;
  if (action.type === "correct") {
    if (
      action.shotType !== undefined &&
      action.shotType !== d.shot?.type?.value
    ) {
      changed = true;
      d.shot = { ...d.shot, type: label(action.shotType) };
      if (action.shotType === "LEAVE") {
        delete d.shot.directionDeg;
        if (action.contactQuality === undefined)
          d.contact = { quality: label("NO_CONTACT") };
      }
    }
    if (
      action.contactQuality !== undefined &&
      action.contactQuality !== d.contact?.quality?.value
    ) {
      changed = true;
      d.contact = { ...d.contact, quality: label(action.contactQuality) };
    }
    if (action.runs !== undefined) {
      if (!Number.isInteger(action.runs) || action.runs < 0 || action.runs > 12)
        throw new Error("Runs must be a whole number from 0 to 12.");
      changed = changed || d.outcome?.runs?.value !== action.runs;
      d.outcome = { ...d.outcome, runs: label(action.runs) };
    }
  }
  d.reviewState =
    changed || d.reviewState === "CORRECTED" ? "CORRECTED" : "CONFIRMED";
  return decodeAnalysis(next);
}
export function progressTrends(
  results: AnalysisResult[],
  includeSimulated = false,
) {
  const ordered = results
    .filter((r) => includeSimulated || !r.engine.isSimulated)
    .sort((a, b) => Date.parse(a.createdAt) - Date.parse(b.createdAt));
  return metricsConfig.metrics
    .filter((m) => m.kind !== "DIRECTION_DISTRIBUTION")
    .map((def) => {
      const points = ordered.flatMap((r) => {
        const m = evaluateMetrics(r).find((m) => m.id === def.id);
        return m?.status === "measured" && m.score !== null
          ? [
              {
                id: r.sessionId,
                date: r.createdAt,
                timestamp: Date.parse(r.createdAt),
                score: m.score,
                sampleSize: m.sampleSize,
                confidence: m.confidence!,
              },
            ]
          : [];
      });
      const first = points[0],
        last = points.at(-1);
      const comparable =
        points.length > 1 &&
        first.sampleSize >= 10 &&
        last!.sampleSize >= 10 &&
        first.confidence !== "LOW" &&
        last!.confidence !== "LOW";
      return {
        id: def.id,
        title: def.title,
        points,
        unmeasuredSessions: ordered.length - points.length,
        comparable,
        change: comparable ? last!.score - first.score : null,
      };
    });
}
