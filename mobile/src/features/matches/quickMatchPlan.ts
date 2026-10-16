import type { Match, ScoringPlayer, ScoringTeam } from "@crick-routes/core/src/scoring/types";
import type { Roster } from "../../data/rosterRepository";
import { planFirstMatch } from "../onboarding/firstMatch";
import { createMatch } from "./matchSetup";
import { isPlaceholderName } from "./ballList";

/**
 * Quick match from the Matches tab (cycle 3, "score now, name later"): two team names and the
 * overs, then straight to scoring. A name that matches a saved team with enough players uses
 * that team and its batting order; any other name becomes a new team with placeholder players
 * ("ACE Player 3"), made by Mei's planFirstMatch so the names and ids match /first-match.
 * New teams and placeholders go to the roster so they can be renamed later.
 */
export function planQuickMatch(input: {
  id: string;
  date: string;
  teamNames: [string, string];
  overs: number;
  playersPerSide: number;
  roster: Pick<Roster, "teams" | "players">;
}): { match: Match; newTeams: ScoringTeam[]; newPlayers: ScoringPlayer[] } {
  const plan = planFirstMatch({
    id: input.id,
    date: input.date,
    teamNames: input.teamNames,
    overs: input.overs,
    playersPerSide: input.playersPerSide,
    format: "standard",
    playerNames: ["", ""],
  });
  const n = input.playersPerSide;
  const sides = plan.teams.map((planned, i) => {
    const wanted = (input.teamNames[i] ?? "").trim().toLowerCase();
    const saved = wanted
      ? input.roster.teams.find((t) => t.name.trim().toLowerCase() === wanted && t.playerIDs.length >= n)
      : undefined;
    const savedLineup = saved
      ?.playerIDs.slice(0, n)
      .map((id) => input.roster.players.find((p) => p.id === id))
      .filter((p): p is ScoringPlayer => !!p);
    if (saved && savedLineup?.length === n) return { team: saved, lineup: savedLineup, isNew: false };
    return { team: planned, lineup: plan.players.filter((p) => planned.playerIDs.includes(p.id)), isNew: true };
  });
  if (sides[0].team.id === sides[1].team.id) throw new Error("Pick two different teams.");
  const match = createMatch({
    id: input.id,
    date: input.date,
    teams: sides.map((s) => s.team),
    overs: input.overs,
    playersPerSide: n,
    format: "standard",
    lineups: sides.map((s) => s.lineup),
  });
  return {
    match,
    newTeams: sides.filter((s) => s.isNew).map((s) => s.team),
    newPlayers: sides.filter((s) => s.isNew).flatMap((s) => s.lineup),
  };
}

/** The match's players still called "ACE Player 3" in the roster: the ones to name. */
export function unnamedPlayers(match: Match, roster: readonly ScoringPlayer[]): ScoringPlayer[] {
  return match.players.flatMap((p) => {
    const current = roster.find((r) => r.id === p.id);
    return current && isPlaceholderName(current.name) ? [current] : [];
  });
}

/** The roster with new names applied (blank entries keep the placeholder). */
export function renamePlayers(players: readonly ScoringPlayer[], names: Record<string, string>): ScoringPlayer[] {
  return players.map((p) => {
    const name = names[p.id]?.trim();
    return name ? { ...p, name } : p;
  });
}
