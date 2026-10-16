import type { MatchEvent } from "@crick-routes/core/src/scoring/types";

/** A firm success for a boundary, a warning pattern for a wicket (design/haptics.ts). */
export type ScoringFeedback = "boundary" | "wicket";

/** What a just-recorded event should feel like, or null for no haptic. Pure, so it is tested. */
export function feedbackFor(event: MatchEvent): ScoringFeedback | null {
  if (event.type !== "ball") return null;
  if (event.wicket) return "wicket";
  if (!event.extra && event.isBoundary && (event.batRuns === 4 || event.batRuns === 6))
    return "boundary";
  return null;
}

