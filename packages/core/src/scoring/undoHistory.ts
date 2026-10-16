import { record, undo } from "./match";
import type { Match, MatchEvent } from "./types";

/**
 * One-tap Undo with Redo (founder decision, 2026-10-13). Undo drops the last event (core
 * `undo`); Redo re-appends the exact event through `record`, the normal append path, so the
 * event log, the journal and sync stay correct and no new event type is needed.
 *
 * The redo stack holds undone events, most recent last. Several undos stack and Redo restores
 * them in order. Any new event (or leaving the screen) clears it: use `[]`.
 */
export type RedoStack = readonly MatchEvent[];

/** Undoes the last event and remembers it for Redo. Null when there is nothing to undo. */
export function undoWithRedo(
  match: Match,
  stack: RedoStack,
): { match: Match; stack: RedoStack; undone: MatchEvent } | null {
  const undone = match.events.at(-1);
  if (!undone) return null;
  return { match: undo(match), stack: [...stack, undone], undone };
}

/**
 * Re-appends the most recently undone event. Null when there is nothing to redo. Throws (as
 * `record` does) if the event is no longer valid, which can't happen while the stack is cleared
 * on every other change.
 */
export function redoFromStack(
  match: Match,
  stack: RedoStack,
): { match: Match; stack: RedoStack; redone: MatchEvent } | null {
  const redone = stack.at(-1);
  if (!redone) return null;
  return { match: record(match, redone), stack: stack.slice(0, -1), redone };
}
