import { deliveries } from "./match";
import type { Match } from "./types";

export const strokeTypes = [
  "drive",
  "cut",
  "pull",
  "hook",
  "flick",
  "glance",
  "sweep",
  "reverseSweep",
  "loft",
  "defence",
  "edge",
  "other",
] as const;
export type StrokeType = (typeof strokeTypes)[number];
export type ShotDistance = "inner" | "outer" | "boundary";
export interface ShotPlacement {
  angleDeg: number;
  distance: ShotDistance;
  type: StrokeType | null;
}
export interface ShotRegion {
  id: string;
  title: string;
  lower: number;
  upper: number;
  centreAngle: number;
  offSide: boolean;
  defaultShot: StrokeType;
}
export const shotRegions: readonly ShotRegion[] = [
  {
    id: "straight",
    title: "Straight",
    lower: -15,
    upper: 15,
    centreAngle: 0,
    offSide: false,
    defaultShot: "drive",
  },
  {
    id: "midOff",
    title: "Mid-off",
    lower: 15,
    upper: 40,
    centreAngle: 28,
    offSide: true,
    defaultShot: "drive",
  },
  {
    id: "cover",
    title: "Cover",
    lower: 40,
    upper: 75,
    centreAngle: 58,
    offSide: true,
    defaultShot: "drive",
  },
  {
    id: "point",
    title: "Point",
    lower: 75,
    upper: 110,
    centreAngle: 92,
    offSide: true,
    defaultShot: "cut",
  },
  {
    id: "thirdMan",
    title: "Third man",
    lower: 110,
    upper: 180,
    centreAngle: 140,
    offSide: true,
    defaultShot: "cut",
  },
  {
    id: "fineLeg",
    title: "Fine leg",
    lower: -180,
    upper: -125,
    centreAngle: -150,
    offSide: false,
    defaultShot: "glance",
  },
  {
    id: "squareLeg",
    title: "Square leg",
    lower: -125,
    upper: -75,
    centreAngle: -100,
    offSide: false,
    defaultShot: "pull",
  },
  {
    id: "midWicket",
    title: "Mid-wicket",
    lower: -75,
    upper: -40,
    centreAngle: -58,
    offSide: false,
    defaultShot: "flick",
  },
  {
    id: "midOn",
    title: "Mid-on",
    lower: -40,
    upper: -15,
    centreAngle: -28,
    offSide: false,
    defaultShot: "drive",
  },
];
/** Swift/Kotlin contract: halves round away from zero, then wrap to -179…180. */
export function normalizeAngle(value: number): number {
  if (!Number.isFinite(value)) throw new Error("Invalid shot angle");
  const rounded = Math.sign(value) * Math.floor(Math.abs(value) + 0.5);
  let angle = rounded % 360;
  if (angle > 180) angle -= 360;
  if (angle <= -180) angle += 360;
  return angle === 0 ? 0 : angle;
}
export function shotPlacement(value: unknown): ShotPlacement {
  if (!value || typeof value !== "object")
    throw new Error("Invalid shot placement");
  const input = value as Record<string, unknown>;
  if (
    typeof input.angleDeg !== "number" ||
    !["inner", "outer", "boundary"].includes(String(input.distance))
  )
    throw new Error("Invalid shot placement");
  return {
    angleDeg: normalizeAngle(input.angleDeg),
    distance: input.distance as ShotDistance,
    type:
      input.type == null
        ? null
        : strokeTypes.includes(input.type as StrokeType)
          ? (input.type as StrokeType)
          : "other",
  };
}
export function shotRegion(angle: number): ShotRegion {
  const value = normalizeAngle(angle);
  return (
    shotRegions.find((r) => r.lower <= value && value < r.upper) ??
    shotRegions[4]
  );
}
/** The inverse (screen tap to batter frame) is the same reflection. */
export function viewAngle(angle: number, hand?: string | null): number {
  return hand === "LEFT" ? -angle : angle;
}
export interface PlacedShot {
  matchID: string;
  innings: number;
  batter: string;
  bowler: string | null;
  runs: number;
  isBoundary: boolean;
  shot: ShotPlacement;
}
export function placedShots(match: Match): PlacedShot[] {
  return deliveries(match).flatMap((d) =>
    d.ball.shot && d.ball.wicket?.kind !== "retiredOut"
      ? [
          {
            matchID: match.config.id,
            innings: d.innings,
            batter: d.striker,
            bowler: d.bowler,
            runs: d.ball.batRuns ?? 0,
            isBoundary: d.ball.isBoundary ?? false,
            shot: shotPlacement(d.ball.shot),
          },
        ]
      : [],
  );
}
export function shotZones(shots: readonly PlacedShot[]) {
  const zones = shotRegions.map((region) => ({
    region,
    shots: 0,
    runs: 0,
    fours: 0,
    sixes: 0,
  }));
  for (const s of shots) {
    const zone = zones.find(
      (z) => z.region.id === shotRegion(s.shot.angleDeg).id,
    )!;
    zone.shots++;
    zone.runs += s.runs;
    if (s.isBoundary && s.runs === 4) zone.fours++;
    if (s.isBoundary && s.runs === 6) zone.sixes++;
  }
  const totalRuns = zones.reduce((sum, z) => sum + z.runs, 0);
  return {
    zones,
    totalShots: shots.length,
    totalRuns,
    offSideShare:
      totalRuns > 0
        ? zones
            .filter((z) => z.region.offSide)
            .reduce((sum, z) => sum + z.runs, 0) / totalRuns
        : null,
    ranked: zones.filter((z) => z.runs > 0).sort((a, b) => b.runs - a.runs),
  };
}
