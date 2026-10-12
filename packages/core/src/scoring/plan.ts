import {
  type Match,
  type MatchEvent,
  type Ball,
  clone,
  reject,
  retirement,
  runsRun,
  normalBall,
} from "./types";
export interface Step {
  event: MatchEvent;
  source: number;
  striker?: string | null;
  bowler?: string | null;
  newBatter?: string | null;
  edited?: boolean;
  keepEnds?: boolean;
  editedAt?: number;
}
export interface Plan {
  steps: Step[];
  squads: Record<string, string[]>;
  overBowlers: Record<string, { bowler: string; before: number }>;
}
function mapEvent(e: MatchEvent, f: (p: string) => string): MatchEvent {
  if (e.type === "startInnings")
    return {
      ...e,
      striker: f(e.striker),
      nonStriker: f(e.nonStriker),
      bowler: f(e.bowler),
    };
  if (e.type === "ball" && e.wicket)
    return {
      ...e,
      wicket: {
        ...e.wicket,
        batter: f(e.wicket.batter),
        fielder: e.wicket.fielder ? f(e.wicket.fielder) : null,
      },
    };
  if (
    e.type === "newBatter" ||
    e.type === "newBowler" ||
    e.type === "retiredHurt"
  )
    return { ...e, player: f(e.player) };
  return e;
}
export function makePlan(match: Match): Plan {
  const squads: Record<string, string[]> = {};
  for (const t of match.teams)
    if (!squads[t.id]) squads[t.id] = [...t.playerIDs];
  const slots: (Step | null)[] = [];
  const overBowlers: Plan["overBowlers"] = {};
  match.events.forEach((event, i) => {
    if (event.type !== "correction") {
      slots.push({
        event:
          event.type === "ball"
            ? { ...normalBall(clone(event)), type: "ball" }
            : clone(event),
        source: i,
      });
      return;
    }
    slots.push(null);
    if (event.edit === "ball") {
      const recorded = match.events[event.target],
        step = slots[event.target];
      if (
        event.target < 0 ||
        event.target >= i ||
        recorded?.type !== "ball" ||
        !step
      )
        reject("invalidCorrection.notABall");
      if (retirement(recorded) !== retirement(event.ball))
        reject("invalidCorrection.retirement");
      step.event = { ...normalBall(clone(event.ball)), type: "ball" };
      step.striker = event.striker;
      step.bowler = event.bowler;
      step.newBatter =
        event.ball.wicket && !retirement(event.ball) && !recorded.wicket
          ? (event.newBatter ?? step.newBatter)
          : null;
      step.edited = true;
      step.editedAt = i;
      step.keepEnds = runsRun(recorded) % 2 !== runsRun(event.ball) % 2;
    } else if (event.edit === "overBowler") {
      if (
        event.innings < 1 ||
        !event.overs.length ||
        event.overs.some((o) => o < 1)
      )
        reject("invalidCorrection.overNotBowled");
      for (const o of event.overs)
        overBowlers[`${event.innings - 1}:${o}`] = {
          bowler: event.bowler,
          before: i,
        };
    } else {
      const swap = (p: string) =>
        p === event.player ? event.with : p === event.with ? event.player : p;
      for (const step of slots)
        if (step) {
          step.event = mapEvent(step.event, swap);
          for (const key of ["striker", "bowler", "newBatter"] as const)
            if (step[key]) step[key] = swap(step[key]!);
        }
      for (const id of Object.keys(squads)) squads[id] = squads[id].map(swap);
      for (const entry of Object.values(overBowlers))
        entry.bowler = swap(entry.bowler);
    }
  });
  slots.forEach((step, i) => {
    const recorded = match.events[i];
    if (
      !step?.edited ||
      recorded.type !== "ball" ||
      !recorded.wicket ||
      step.event.type !== "ball" ||
      step.event.wicket
    )
      return;
    for (let j = i + 1; j < (step.editedAt ?? match.events.length); j++) {
      const e = match.events[j];
      if (["startInnings", "ball", "retiredHurt"].includes(e.type)) break;
      if (e.type === "newBatter" && slots[j]) {
        slots[j] = null;
        break;
      }
    }
  });
  return {
    squads,
    overBowlers,
    steps: slots.filter((s): s is Step => s !== null),
  };
}
