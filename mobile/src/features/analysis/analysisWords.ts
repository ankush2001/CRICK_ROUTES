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
  const gap = movementGapFor(d);
  if (gap) parts.push(gap.reason);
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

export type MovementGap = NonNullable<Delivery["movementGap"]>;

/**
 * Why a ball has no body-movement measurements (contract 1.4 `movementGap`), in plain words with
 * one tip each. Shown where the body measurements would be, so a blank is never left unexplained.
 */
export const movementGapWords: Record<MovementGap, { reason: string; short: string; tip: string }> = {
  BATTER_HIDDEN: {
    reason: "Batter hidden by the bowler",
    short: "hidden by the bowler",
    tip: "Film side-on so no one stands between the phone and the batter.",
  },
  BATTER_TOO_FAR: {
    reason: "Batter too far from the camera",
    short: "too far from the camera",
    tip: "Film side-on from about 10–15 m.",
  },
  BATTER_NOT_FOUND: {
    reason: "Couldn't find the batter",
    short: "batter not found",
    tip: "Keep the batter's whole body in the picture at the crease.",
  },
};

/** The reason for one ball, or null when the engine gave none (older results): never guessed. */
export function movementGapFor(d: Delivery) {
  return !d.movement && d.movementGap ? movementGapWords[d.movementGap] ?? null : null;
}

/**
 * The session line: "Body movement measured on 10 of 12 balls · 2 hidden by the bowler".
 * Balls marked "Not a delivery" are left out. Only returned when the engine said why at least one
 * ball is missing (contract 1.4), so older results look exactly as they did. Balls with no
 * measurements and no reason are counted as "not measured", never given a reason.
 */
export function movementSummary(deliveries: Delivery[]): { text: string; gapIds: string[] } | null {
  const balls = deliveries.filter((d) => d.reviewState !== "REJECTED");
  const gaps = balls.filter((d) => movementGapFor(d));
  if (!gaps.length) return null;
  const measured = balls.filter((d) => d.movement).length;
  const parts = [`Body movement measured on ${measured} of ${balls.length} ${balls.length === 1 ? "ball" : "balls"}`];
  for (const code of Object.keys(movementGapWords) as MovementGap[]) {
    const n = gaps.filter((d) => d.movementGap === code).length;
    if (n) parts.push(`${n} ${movementGapWords[code].short}`);
  }
  const unexplained = balls.length - measured - gaps.length;
  if (unexplained > 0) parts.push(`${unexplained} not measured`);
  return { text: parts.join(" · "), gapIds: gaps.map((d) => d.id) };
}
