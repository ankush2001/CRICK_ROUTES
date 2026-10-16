import * as Haptics from "expo-haptics";
import type { MatchEvent } from "@crick-routes/core/src/scoring/types";
import { feedbackFor, type ScoringFeedback } from "./scoringFeedback";

export { feedbackFor, type ScoringFeedback };

/**
 * Scoring haptics (founder decision, 2026-10-13): a firm success for a boundary and a distinct
 * warning pattern for a wicket. Only for a ball that has just been recorded, never for undo,
 * corrections or replaying the event log. Needs a native build; the simulator can't play it.
 */
/** Plays the pattern. Failures (no haptic engine, Low Power Mode) are ignored. */
export function playFeedback(kind: ScoringFeedback): void {
  const run =
    kind === "wicket"
      ? Haptics.notificationAsync(Haptics.NotificationFeedbackType.Warning)
      : Haptics.notificationAsync(Haptics.NotificationFeedbackType.Success);
  void run.catch(() => {});
}

/** Plays the haptic for a recorded event when the scorer has haptics on. */
export function scoringHaptic(event: MatchEvent, enabled: boolean): ScoringFeedback | null {
  const kind = enabled ? feedbackFor(event) : null;
  if (kind) playFeedback(kind);
  return kind;
}
