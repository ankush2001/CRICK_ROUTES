import { validateContract } from "../contracts";
import {
  type Match,
  type MatchEvent,
  type Correction,
  ScoringError,
  clone,
  reject,
  normalBall,
} from "./types";
import { makePlan } from "./plan";
import { Reducer } from "./reducer";
export * from "./types";
export function decodeMatch(value: unknown): Match {
  const validation = validateContract("match", value);
  if (!validation.valid) throw new ScoringError("invalidMatch");
  const match = clone(value as Match);
  match.events = match.events.map((e) =>
    e.type === "ball"
      ? { ...normalBall(e), type: "ball" }
      : e.type === "correction" && e.edit === "ball"
        ? { ...e, ball: normalBall(e.ball) }
        : e,
  );
  replay(match);
  return match;
}
export function reducerFor(match: Match) {
  const reducer = new Reducer(match, makePlan(match));
  for (const step of reducer.plan.steps) reducer.applyStep(step);
  return reducer;
}
export function replay(match: Match) {
  return reducerFor(match).snapshot();
}
export function deliveries(match: Match) {
  return reducerFor(match).trace;
}
export function undo(match: Match): Match {
  return { ...clone(match), events: clone(match.events.slice(0, -1)) };
}
function validateCorrection(match: Match, correction: Correction) {
  const beforeReducer = reducerFor(match),
    before = beforeReducer.snapshot(),
    bp = beforeReducer.plan;
  if (correction.edit === "ball") {
    if (
      correction.target < 0 ||
      correction.target >= match.events.length ||
      match.events[correction.target].type !== "ball"
    )
      reject("invalidCorrection.notABall");
  } else if (correction.edit === "overBowler") {
    const inn = before.innings[correction.innings - 1];
    if (
      !inn ||
      !correction.overs.length ||
      correction.overs.some(
        (o) => o < 1 || o > inn.overs.filter((o) => o.balls.length).length,
      )
    )
      reject("invalidCorrection.overNotBowled");
  } else {
    if (correction.player === correction.with)
      reject("invalidCorrection.noChange");
    const teamOf = (p: string) =>
      Object.entries(bp.squads).find(([, s]) => s.includes(p))?.[0];
    const a = teamOf(correction.player),
      b = teamOf(correction.with);
    if (!a && !b) reject("invalidCorrection.unknownPlayer");
    if (a && b && a !== b) reject("invalidCorrection.swapAcrossTeams");
  }
  const candidate = { ...match, events: [...match.events, correction] },
    plan = makePlan(candidate),
    r = new Reducer(candidate, plan);
  for (const step of plan.steps) {
    const live = r.live,
      last = r.innings.at(-1),
      needsBatter = live?.needsBatter,
      needsBowler = live?.needsBowler,
      complete = last?.state.isComplete;
    try {
      r.applyStep(step);
    } catch (error) {
      if (!(error instanceof ScoringError)) throw error;
      let reason: string;
      if (error.code.startsWith("invalidCorrection.")) throw error;
      if (error.code === "bowlerCannotBowlConsecutiveOvers")
        reason = "consecutiveOvers";
      else if (error.code === "bowlerOverLimit") reason = "overLimit";
      else if (
        error.code === "invalidBall" &&
        correction.edit === "ball" &&
        step.source === correction.target
      )
        reason = "invalidBall";
      else if (
        error.code === "playerAlreadyOut" ||
        error.code === "unknownPlayer"
      )
        reason = error.code;
      else if (step.event.type === "startInnings" && live)
        reason = "inningsWouldNotEnd";
      else if (step.event.type !== "startInnings" && complete && !live)
        reason = "inningsWouldEnd";
      else if (live && step.event.type === "ball" && needsBatter)
        reason = "newBatterNeeded";
      else if (live && step.event.type === "ball" && needsBowler)
        reason = "overLengthChanged";
      else reason = "laterEventInvalid";
      reject(`invalidCorrection.${reason}`);
    }
  }
  const after = r.snapshot();
  for (
    let i = 0;
    i < Math.min(before.innings.length, after.innings.length);
    i++
  )
    for (const [j, was] of before.innings[i].overs.entries())
      if (was.isComplete) {
        const now = after.innings[i].overs[j];
        if (!now?.isComplete || now.balls.length !== was.balls.length)
          reject("invalidCorrection.overLengthChanged");
      }
  const canonical = (value: unknown): unknown =>
    Array.isArray(value)
      ? value.map(canonical)
      : value && typeof value === "object"
        ? Object.fromEntries(
            Object.entries(value)
              .sort(([a], [b]) => a.localeCompare(b))
              .map(([k, v]) => [k, canonical(v)]),
          )
        : value;
  const same = (a: unknown, b: unknown) =>
    JSON.stringify(canonical(a)) === JSON.stringify(canonical(b));
  if (
    same(before, after) &&
    same(bp.squads, plan.squads) &&
    same(
      bp.steps.map((s) => s.event),
      plan.steps.map((s) => s.event),
    )
  )
    reject("invalidCorrection.noChange");
}
export function record(match: Match, event: MatchEvent): Match {
  const raw = clone(event);
  const e: MatchEvent =
    raw.type === "ball"
      ? { ...normalBall(raw), type: "ball" }
      : raw.type === "correction" && raw.edit === "ball"
        ? { ...raw, ball: normalBall(raw.ball) }
        : raw;
  const candidate = { ...clone(match), events: [...clone(match.events), e] };
  if (!validateContract("match", candidate).valid) reject("invalidMatch");
  if (e.type === "correction") validateCorrection(match, e);
  else replay(candidate);
  return candidate;
}
