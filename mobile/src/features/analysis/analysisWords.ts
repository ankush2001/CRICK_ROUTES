import type { Delivery } from "@crick-routes/core/src/analysis";

/** Plain words for analysis codes. Pure, so they are unit-tested. */
export const statusWords: Record<string, string> = {
  UPLOADED: "Saving didn't finish",
  QUEUED: "Analysis didn't finish",
  PROCESSING: "Analysis didn't finish",
  PARTIALLY_ANALYZED: "Partly analysed",
  COMPLETED: "Analysed",
  FAILED: "Analysis failed",
  LOW_CONFIDENCE: "Low confidence",
  INSUFFICIENT_DATA: "Too few balls to analyse",
};

export const reviewWords: Record<Delivery["reviewState"], string> = {
  UNREVIEWED: "Not reviewed",
  CONFIRMED: "Confirmed by you",
  CORRECTED: "Corrected by you",
  REJECTED: "Not a delivery",
};

/** COVER_DRIVE → "Cover drive". */
export function words(id?: string | null): string {
  if (!id) return "";
  const w = id.replace(/_/g, " ").toLowerCase();
  return w.charAt(0).toUpperCase() + w.slice(1);
}

/** Single-value confidence: high at least 0.8, low below 0.6 (design/tokens.json). */
export const lowConfidence = (value: number) => value < 0.6;

/** "Ball 3 · Cover drive · Middled · 6.2 m": what a ball row and VoiceOver say. */
export function deliverySummary(d: Delivery): string {
  const parts = [`Ball ${d.index}`];
  parts.push(words(d.shot?.type?.value) || "Shot not measured");
  parts.push(words(d.contact?.quality?.value) || "contact not measured");
  if (d.ball?.lengthM) parts.push(`${d.ball.lengthM.value.toFixed(1)} m from the stumps`);
  if (d.reviewState !== "UNREVIEWED") parts.push(reviewWords[d.reviewState]);
  return parts.join(" · ");
}

/** Where the pitch map is drawn, as 0–1 fractions across and down the drawing. */
export function pitchPosition(p: { x: number; y: number }) {
  return {
    left: Math.max(0, Math.min(1, (p.x + 1.5) / 3)),
    top: Math.max(0, Math.min(1, 1 - p.y / 20.12)),
  };
}

/**
 * The spoken summary of a pitch map for VoiceOver's adjustable element:
 * "12 deliveries, 2 low confidence. Ball 3 selected."
 */
export function pitchMapSummary(points: { index: number; confidence: number }[], selected?: number) {
  const low = points.filter((p) => lowConfidence(p.confidence)).length;
  return (
    `${points.length} ${points.length === 1 ? "delivery" : "deliveries"} with a pitch point` +
    (low ? `, ${low} low confidence` : "") +
    (selected !== undefined ? `. Ball ${selected} selected` : "")
  );
}
