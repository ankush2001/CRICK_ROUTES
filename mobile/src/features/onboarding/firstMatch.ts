import type { Match, ScoringPlayer, ScoringTeam } from "@crick-routes/core/src/scoring/types";
import { createMatch, type Setup } from "../matches/matchSetup";

/**
 * The guided first match (cycle 2): two team names, a format, and optional player names, in
 * one flow. "Score now, name players later": a blank name becomes "AC Player 3", saved to the
 * roster so it can be renamed in Teams. Pure, so it is unit-tested.
 */
export interface FirstMatchInput {
  id: string;
  date: string;
  teamNames: [string, string];
  overs: number;
  playersPerSide: number;
  format: Setup["format"];
  /** One name per line (or comma), per team; blanks are filled in. */
  playerNames: [string, string];
}

export const teamColours = ["#F97316", "#38BDF8"] as const;

/** "Riverside CC" → "RIV"; "Aces" → "ACE". Unique between the two teams. */
export function shortNameFor(name: string, other?: string): string {
  const words = name.trim().split(/\s+/).filter(Boolean);
  let short =
    words.length > 1
      ? words.map((w) => w[0]).join("").slice(0, 3)
      : (words[0] ?? "").slice(0, 3);
  short = short.toUpperCase() || "TM";
  if (other && short === other) short = `${short.slice(0, 2)}2`;
  return short;
}

export const splitNames = (text: string) =>
  text
    .split(/[\n,]/)
    .map((n) => n.trim())
    .filter(Boolean);

export function planFirstMatch(input: FirstMatchInput): {
  teams: ScoringTeam[];
  players: ScoringPlayer[];
  match: Match;
} {
  const names = input.teamNames.map((n, i) => n.trim() || (i ? "Away" : "Home")) as [string, string];
  if (names[0].toLowerCase() === names[1].toLowerCase())
    throw new Error("Give the two teams different names.");
  const shortA = shortNameFor(names[0]),
    shorts = [shortA, shortNameFor(names[1], shortA)];
  const teams: ScoringTeam[] = names.map((name, i) => ({
    id: `team_${input.id}_${i + 1}`,
    name,
    shortName: shorts[i]!,
    colorHex: teamColours[i]!,
    playerIDs: [],
  }));
  const lineups = teams.map((team, i) => {
    const given = splitNames(input.playerNames[i]!);
    return Array.from({ length: input.playersPerSide }, (_, n) => ({
      id: `player_${input.id}_${i + 1}_${n + 1}`,
      name: given[n] ?? `${team.shortName} Player ${n + 1}`,
    }));
  });
  teams.forEach((t, i) => (t.playerIDs = lineups[i]!.map((p) => p.id)));
  const match = createMatch({
    id: input.id,
    date: input.date,
    teams: teams.map(({ id, name, shortName }) => ({ id, name, shortName })),
    overs: input.overs,
    playersPerSide: input.playersPerSide,
    format: input.format,
    lineups,
  });
  return { teams, players: lineups.flat(), match };
}
