import type { Match, ScoringPlayer, ScoringTeam } from "@crick-routes/core/src/scoring/types";
import { leaderboard, usesHouseRules, type FormatFilter } from "@crick-routes/core/src/scoring/stats";
import type { StoredMatch } from "../../data/matchRepository";
import type { WheelShot } from "../../components/wagonWheelText";
import { wheelShots } from "../matches/shots";

/**
 * Coach data for the player profile and the team view (usability panel #7). Every figure here
 * comes from scored balls through the scoring engine; nothing is estimated or filled in.
 */

export interface CareerWheel {
  /** Every ball this player faced that has a recorded direction, oldest match first. */
  shots: WheelShot[];
  /** Matches in the format that have at least one of those shots. */
  matches: number;
  /** Matches the engine couldn't replay, left out (the same rule as careerStats). */
  skippedMatchIds: string[];
}

const inFormat = (m: Match, filter: FormatFilter) =>
  filter === "all" || usesHouseRules(m) === (filter === "houseRules");

/**
 * The career wagon wheel: the same `wheelShots` the match wheel draws, for one batter across
 * every saved match in the format. Only shots with a recorded direction count.
 */
export function careerWheel(matches: readonly Match[], playerId: string, filter: FormatFilter): CareerWheel {
  const shots: WheelShot[] = [],
    skippedMatchIds: string[] = [];
  let withShots = 0;
  for (const m of matches) {
    if (!inFormat(m, filter)) continue;
    let mine: WheelShot[];
    try {
      mine = wheelShots(m).filter((s) => s.batter === playerId);
    } catch {
      skippedMatchIds.push(m.config.id);
      continue;
    }
    if (mine.length) withShots++;
    shots.push(...mine);
  }
  return { shots, matches: withShots, skippedMatchIds };
}

/** Saved matches this team played (by the roster team's id), newest first. */
export function teamMatches(stored: readonly StoredMatch[], teamId: string): StoredMatch[] {
  return stored
    .filter((r) => r.match.config.teamA === teamId || r.match.config.teamB === teamId)
    .sort((a, b) => (Date.parse(b.match.config.date) || 0) - (Date.parse(a.match.config.date) || 0));
}

export interface TopPerformers {
  runs: { player: ScoringPlayer; value: number }[];
  wickets: { player: ScoringPlayer; value: number }[];
  /** How many matches the figures come from. */
  matches: number;
}

/**
 * The squad's leading run-scorers and wicket-takers in this team's matches (all formats), via
 * the engine's `leaderboard`. A player with no runs or no wickets in those matches isn't listed.
 */
export function topPerformers(
  team: ScoringTeam,
  players: readonly ScoringPlayer[],
  stored: readonly StoredMatch[],
  limit = 3,
): TopPerformers {
  const played = teamMatches(stored, team.id).map((r) => r.match);
  const squad = team.playerIDs
    .map((id) => players.find((p) => p.id === id))
    .filter((p): p is ScoringPlayer => !!p);
  const named = (rows: { player: string; value: number }[]) =>
    rows
      .filter((r) => r.value > 0)
      .map((r) => ({ player: squad.find((p) => p.id === r.player)!, value: r.value }));
  return {
    runs: named(leaderboard("runs", squad, played, limit, "all")),
    wickets: named(leaderboard("wickets", squad, played, limit, "all")),
    matches: played.length,
  };
}
