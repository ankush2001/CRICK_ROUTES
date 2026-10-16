/**
 * Confidence words, mirroring DESIGN.md "Confidence badge": levels are never invented by the
 * UI. An aggregate uses the sample size and the mean confidence (high: at least 20 balls and
 * 0.8; medium: at least 10 balls and 0.65; otherwise low). A single 0–1 value uses the token
 * thresholds (high at least 0.8, low below 0.6).
 */
import { confidenceLevel } from "@crick-routes/core/src/analysis/config";

export type ConfidenceLevel ="high" | "medium" | "low" | "notMeasurable";

export function aggregateLevel(sampleSize: number, meanConfidence: number): ConfidenceLevel {
  if (!sampleSize || !Number.isFinite(meanConfidence)) return "notMeasurable";
  // The domain owns the thresholds; the UI only maps them to words.
  return confidenceLevel(sampleSize, meanConfidence).toLowerCase() as ConfidenceLevel;
}

export function singleLevel(value: number | null | undefined): ConfidenceLevel {
  if (value === null || value === undefined || !Number.isFinite(value)) return "notMeasurable";
  return value >= 0.8 ? "high" : value < 0.6 ? "low" : "medium";
}

const names: Record<ConfidenceLevel, string> = {
  high: "High",
  medium: "Medium",
  low: "Low",
  notMeasurable: "Not measurable",
};

/** "Medium · 18 balls" on screen; "Medium confidence, based on 18 balls" for VoiceOver. */
export function confidenceText(level: ConfidenceLevel, sampleSize?: number, simulated = false) {
  const balls = sampleSize !== undefined && level !== "notMeasurable"
    ? `${sampleSize} ${sampleSize === 1 ? "ball" : "balls"}`
    : "";
  const shown = balls ? `${names[level]} · ${balls}` : names[level];
  const spoken =
    (level === "notMeasurable"
      ? "Not measurable"
      : `${names[level]} confidence${balls ? `, based on ${balls}` : ""}`) +
    (simulated ? ". Simulated" : "");
  return { shown, spoken, bars: level === "high" ? 3 : level === "medium" ? 2 : level === "low" ? 1 : 0 };
}
