import {
  fitCalibration,
  tapsFromContract,
  type PitchCalibration,
} from "@crick-routes/core/src/analysis/ballCalibration";
import type { AnalysisRequest } from "../../data/analysisEngine";
import { calibrationFromTaps, tapsFromPitchPoints } from "./captureTiming";

/**
 * The "Analyse this video" card as three questions (analysis rescue B). Everything here is
 * plain data so the rules can be tested without rendering.
 */
export type PhoneSpot = "SIDE_ON" | "BEHIND_BOWLER" | "BEHIND_BATTER";
export type SessionKind = "NETS" | "MATCH";
export type Hand = "RIGHT" | "LEFT";
export type Profile = AnalysisRequest["captureProfile"];
export type BowlerType = "PACE" | "SPIN" | "MACHINE";
export type BallType = "UNKNOWN" | "LEATHER" | "TENNIS";
/** "Not in the list": the batter isn't a saved player, so we ask the hand instead. */
export const someoneElse = "someone-else";

export interface SetupAnswers {
  spot: PhoneSpot | null;
  /** Side-on only: which side of the pitch the phone stood. Off side unless changed. */
  side: "OFF" | "LEG";
  kind: SessionKind | null;
  batterId: string;
  /** Used when the batter isn't a saved player or their hand isn't known. */
  hand: Hand;
  profile: Profile;
  bowlerType: BowlerType;
  ballType: BallType;
}

export function firstSetup(defaultHand: Hand, batterId?: string): SetupAnswers {
  return {
    spot: null,
    side: "OFF",
    kind: null,
    batterId: batterId ?? someoneElse,
    hand: defaultHand,
    profile: "TRIPOD_NETS",
    bowlerType: "PACE",
    ballType: "UNKNOWN",
  };
}

const oneOf = <T extends string>(v: unknown, allowed: readonly T[]): v is T =>
  typeof v === "string" && (allowed as readonly string[]).includes(v);

/**
 * Remembered answers over the first-time defaults. Anything missing or invalid falls back, so a
 * damaged file never blocks analysis. A batter opened from their profile wins over memory.
 * Bowler names are never remembered: they stay with each video.
 */
export function restoreSetup(saved: unknown, defaultHand: Hand, batterId?: string): SetupAnswers {
  const base = firstSetup(defaultHand, batterId);
  if (!saved || typeof saved !== "object") return base;
  const s = saved as Record<string, unknown>;
  return {
    spot: oneOf(s.spot, ["SIDE_ON", "BEHIND_BOWLER", "BEHIND_BATTER"] as const) ? s.spot : base.spot,
    side: oneOf(s.side, ["OFF", "LEG"] as const) ? s.side : base.side,
    kind: oneOf(s.kind, ["NETS", "MATCH"] as const) ? s.kind : base.kind,
    batterId:
      batterId ??
      (typeof s.batterId === "string" && s.batterId.length > 0 && s.batterId.length <= 64
        ? s.batterId
        : base.batterId),
    hand: oneOf(s.hand, ["RIGHT", "LEFT"] as const) ? s.hand : base.hand,
    profile: oneOf(s.profile, ["TRIPOD_NETS", "HIGH_FPS", "HANDHELD", "BROADCAST"] as const)
      ? s.profile
      : base.profile,
    bowlerType: oneOf(s.bowlerType, ["PACE", "SPIN", "MACHINE"] as const) ? s.bowlerType : base.bowlerType,
    ballType: oneOf(s.ballType, ["UNKNOWN", "LEATHER", "TENNIS"] as const) ? s.ballType : base.ballType,
  };
}

export type Player = { id: string; name: string; battingHand?: string };

/** The batter's saved hand when we know it; otherwise the hand asked on the card. */
export function battingHandFor(answers: SetupAnswers, players: readonly Player[]): Hand {
  const p = players.find((x) => x.id === answers.batterId);
  return p?.battingHand === "LEFT" || p?.battingHand === "RIGHT" ? p.battingHand : answers.hand;
}

/** True when the card must ask "Which hand?" because the batter's hand isn't saved. */
export function asksHand(answers: SetupAnswers, players: readonly Player[]): boolean {
  const p = players.find((x) => x.id === answers.batterId);
  return !p || (p.battingHand !== "LEFT" && p.battingHand !== "RIGHT");
}

export function cameraPositionFor(answers: SetupAnswers): AnalysisRequest["cameraPosition"] {
  if (answers.spot === "BEHIND_BOWLER") return "BEHIND_BOWLER";
  if (answers.spot === "BEHIND_BATTER") return "BEHIND_BATTER";
  return answers.side === "LEG" ? "SIDE_ON_LEG" : "SIDE_ON_OFF";
}

export function modeFor(answers: SetupAnswers): AnalysisRequest["mode"] {
  if (answers.kind === "MATCH") return "MATCH";
  return answers.bowlerType === "MACHINE" ? "BOWLING_MACHINE" : "NETS";
}

/** "Answer where the phone was and nets or match to analyse.", or null when all answered. */
export function analyseHint(answers: SetupAnswers): string | null {
  const left = [
    ...(answers.spot ? [] : ["where the phone was"]),
    ...(answers.kind ? [] : ["nets or match"]),
  ];
  return left.length ? `Answer ${left.join(" and ")} to analyse.` : null;
}

/** Shown under "More details" so nobody has to open it to know what it holds. */
export function detailsSummary(answers: SetupAnswers, bowlerName: string): string {
  const profile = {
    TRIPOD_NETS: "Phone on a stand",
    HIGH_FPS: "High frame rate",
    HANDHELD: "Handheld",
    BROADCAST: "TV or streamed clip",
  }[answers.profile];
  const bowler = { PACE: "pace", SPIN: "spin", MACHINE: "bowling machine" }[answers.bowlerType];
  const ball = { UNKNOWN: "ball not set", LEATHER: "leather ball", TENNIS: "tennis ball" }[answers.ballType];
  return `${profile} · ${bowlerName.trim() || "Bowler 1"}, ${bowler} · ${ball}`;
}

/* ---------- Mark the pitch ---------- */

type V3 = [number, number, number];
/** Pitch lines in metres, bowler's end stumps at the origin (ballCalibration's frame). */
const pitchLines: readonly [V3, V3][] = [
  // Pitch edges (10 ft wide), from just behind each set of stumps.
  [[-1.52, -1.22, 0], [-1.52, 21.34, 0]],
  [[1.52, -1.22, 0], [1.52, 21.34, 0]],
  // Popping creases.
  [[-1.83, 1.22, 0], [1.83, 1.22, 0]],
  [[-1.83, 18.9, 0], [1.83, 18.9, 0]],
  // Bowling creases (8 ft 8 in).
  [[-1.32, 0, 0], [1.32, 0, 0]],
  [[-1.32, 20.12, 0], [1.32, 20.12, 0]],
  // Stumps (28 in), so the check also shows height.
  ...[-0.114, 0, 0.114].flatMap((x): [V3, V3][] => [
    [[x, 0, 0], [x, 0, 0.711]],
    [[x, 20.12, 0], [x, 20.12, 0.711]],
  ]),
];

/** The fitted pitch drawn back on the frame, as polylines in normalised (0..1) image points. */
export function pitchOutline(cal: PitchCalibration): [number, number][][] {
  const cam = cal.camera;
  return pitchLines
    .map(([a, b]) => {
      const out: [number, number][] = [];
      for (let i = 0; i <= 24; i++) {
        const t = i / 24,
          p = cam.project([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t]);
        // Points behind or right at the lens can't be drawn.
        if (p.depth > 0.1) out.push([p.point.u / cam.width, p.point.v / cam.height]);
      }
      return out;
    })
    .filter((line) => line.length > 1);
}

export type PitchFit =
  | {
      ok: true;
      calibration: NonNullable<AnalysisRequest["calibration"]>;
      outline: [number, number][][];
    }
  | { ok: false; reason: string };

/**
 * Fits the six marked points (in `pitchPointSteps` order) the way the engine will, so the user
 * sees the pitch it found before analysing. Never invents a point: a failed fit says so, and
 * the engine fits again on its own.
 */
export function fitPitch(
  points: readonly (readonly [number, number])[],
  hand: Hand,
  width: number,
  height: number,
): PitchFit {
  let calibration: NonNullable<AnalysisRequest["calibration"]>;
  try {
    calibration = calibrationFromTaps(tapsFromPitchPoints(points), hand);
  } catch (e) {
    return { ok: false, reason: plainFitError(e) };
  }
  const pairs = tapsFromContract(calibration, hand, width, height);
  const cal = pairs ? fitCalibration(pairs, width, height) : null;
  if (!cal)
    return {
      ok: false,
      reason:
        "These points don't make a pitch shape. Check each dot is on the right spot, or start again on a clearer frame.",
    };
  return { ok: true, calibration, outline: pitchOutline(cal) };
}

function plainFitError(e: unknown): string {
  const m = e instanceof Error ? e.message : "";
  if (/far stumps must be above/.test(m))
    return "The far stumps should be higher up the picture than the near stumps. Check the first two dots.";
  if (/left and right crease ends/.test(m))
    return "A crease's left and right ends look swapped. Check the crease dots.";
  return "Mark all six points inside the picture.";
}
