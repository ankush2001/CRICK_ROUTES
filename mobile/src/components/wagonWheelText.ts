import {
  shotRegion,
  shotZones,
  type PlacedShot,
  type ShotPlacement,
  type StrokeType,
} from "@crick-routes/core/src/scoring/shots";
import type { Dismissal } from "@crick-routes/core/src/scoring/types";
import { distanceWords } from "./fieldGeometry";

/** One placed ball on a wagon wheel, with what the scorecard needs to show it again. */
export interface WheelShot {
  eventIndex: number;
  innings: number;
  /** "3.2" */
  label: string;
  batter: string;
  bowler: string | null;
  runs: number;
  isBoundary: boolean;
  wicket: Dismissal | null;
  shot: ShotPlacement;
}

export const strokeWords: Record<StrokeType, string> = {
  drive: "Drive",
  cut: "Cut",
  pull: "Pull",
  hook: "Hook",
  flick: "Flick",
  glance: "Glance",
  sweep: "Sweep",
  reverseSweep: "Reverse sweep",
  loft: "Lofted",
  defence: "Defence",
  edge: "Edge",
  other: "Other",
};

const plural = (n: number, one: string, many = `${one}s`) => `${n} ${n === 1 ? one : many}`;

/** Runs and shots per region (core `shotZones`), for the legend and the spoken summary. */
export function zonesFor(shots: readonly WheelShot[]) {
  return shotZones(
    shots.map(
      (s): PlacedShot => ({
        matchID: "",
        innings: s.innings,
        batter: s.batter,
        bowler: s.bowler,
        runs: s.runs,
        isBoundary: s.isBoundary,
        shot: s.shot,
      }),
    ),
  );
}

/**
 * The wheel as one sentence for VoiceOver: "Kohli, 48 runs from 12 placed shots: 22 through
 * cover, 12 through mid-wicket. 70 percent of runs on the off side."
 */
export function wheelSummary(title: string, shots: readonly WheelShot[]): string {
  const zones = zonesFor(shots);
  if (!zones.totalShots) return `${title}: no placed shots yet.`;
  const head = `${title}, ${plural(zones.totalRuns, "run")} from ${plural(zones.totalShots, "placed shot")}`;
  if (!zones.ranked.length) return `${head}.`;
  const parts = zones.ranked.map((z) => `${z.runs} through ${z.region.title.toLowerCase()}`);
  const off =
    zones.offSideShare === null ? "" : ` ${Math.round(zones.offSideShare * 100)} percent of runs on the off side.`;
  return `${head}: ${parts.join(", ")}.${off}`;
}

/** What one line on the wheel is: "3.2: Four, cover, drive, boundary". */
export function shotWords(s: WheelShot): string {
  const what = s.wicket
    ? "Wicket"
    : s.isBoundary
      ? s.runs === 6
        ? "Six"
        : "Four"
      : plural(s.runs, "run");
  const stroke = s.shot.type ? `, ${strokeWords[s.shot.type].toLowerCase()}` : "";
  return `${s.label}: ${what}, ${shotRegion(s.shot.angleDeg).title.toLowerCase()}${stroke}, ${distanceWords[s.shot.distance].toLowerCase()}`;
}
