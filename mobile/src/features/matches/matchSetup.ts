import {
  decodeMatch,
  type Match,
  type HouseRules,
  type ScoringPlayer,
} from "@crick-routes/core/src/scoring/match";
import type { Team } from "../../data/teamRepository";
export interface Setup {
  id: string;
  date: string;
  teams: Team[];
  overs: number;
  playersPerSide: number;
  format: "standard" | "box" | "gully" | "custom";
  ballsPerOver?: number;
  maxOversPerBowler?: number;
  wideRuns?: number;
  noBallRuns?: number;
  venue?: string;
  houseRules?: HouseRules;
  names?: [string[], string[]];
  lineups?: readonly (readonly ScoringPlayer[])[];
}
export function createMatch(input: Setup): Match {
  if (
    input.teams.length !== 2 ||
    input.teams[0].id === input.teams[1].id ||
    !Number.isInteger(input.overs) ||
    input.overs < 1 ||
    input.overs > 100 ||
    !Number.isInteger(input.playersPerSide) ||
    input.playersPerSide < 2 ||
    input.playersPerSide > 20
  )
    throw new Error(
      "Choose two different teams, 1–100 overs and 2–20 players per side.",
    );
  if (
    input.lineups &&
    (input.lineups.length !== 2 ||
      input.lineups.some((l) => l.length !== input.playersPerSide) ||
      new Set(input.lineups.flat().map((p) => p.id)).size !==
        input.playersPerSide * 2)
  )
    throw new Error(
      "Select different players for each side, matching the number of players per side.",
    );
  for (const [label, n, min, max] of [
    ["Balls per over", input.ballsPerOver ?? 6, 1, 12],
    ["Wide runs", input.wideRuns ?? 1, 0, 10],
    ["No-ball runs", input.noBallRuns ?? 1, 0, 10],
    [
      "Bowler over limit",
      input.maxOversPerBowler ?? input.overs,
      1,
      input.overs,
    ],
    ["Retirement limit", input.houseRules?.retireAt ?? 1, 1, 1000],
  ] as const)
    if (!Number.isInteger(n) || n < min || n > max)
      throw new Error(`${label} must be a whole number from ${min} to ${max}.`);
  const teams = input.teams.map((t, i) => ({
    ...t,
    colorHex: i ? "#2563EB" : "#F97316",
    playerIDs:
      input.lineups?.[i]?.map((p) => p.id) ??
      Array.from(
        { length: input.playersPerSide },
        (_, n) => `p_${input.id}_${i}_${n + 1}`,
      ),
  }));
  const players = input.lineups
    ? input.lineups.flat().map((p) => ({ ...p }))
    : teams.flatMap((t, i) =>
        t.playerIDs.map((id, n) => ({
          id,
          name:
            input.names?.[i]?.[n]?.trim() || `${t.shortName} Player ${n + 1}`,
        })),
      );
  const houseRules: HouseRules | undefined =
    input.format === "box"
      ? {
          lastManStanding: true,
          sideWall: { runs: 1 },
          backWall: { runs: 2 },
          roof: { out: true },
          freeHit: true,
        }
      : input.format === "gully"
        ? { lastManStanding: true, retireAt: 25, retiredCanReturn: true }
        : input.format === "custom"
          ? input.houseRules
          : undefined;
  return decodeMatch({
    config: {
      id: input.id,
      teamA: teams[0].id,
      teamB: teams[1].id,
      oversPerInnings: input.overs,
      ballsPerOver: input.ballsPerOver ?? 6,
      playersPerSide: input.playersPerSide,
      wideRuns: input.wideRuns ?? 1,
      noBallRuns: input.noBallRuns ?? 1,
      date: input.date,
      ...(input.venue?.trim() ? { venue: input.venue.trim() } : {}),
      ...(input.maxOversPerBowler
        ? { maxOversPerBowler: input.maxOversPerBowler }
        : {}),
      format: input.format,
      ...(houseRules ? { houseRules } : {}),
    },
    teams,
    players,
    events: [],
  });
}
