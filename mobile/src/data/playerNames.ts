import type { Match, ScoringPlayer } from "@crick-routes/core/src/scoring/types";

/**
 * Player names are resolved when a match is shown, never written back (founder decision,
 * 2026-10-14). Renaming a roster player, including the "ACE Player 3" placeholders that
 * /first-match creates, shows the new name in every past match, while the stored match events,
 * setup snapshot, journal and sync log stay exactly as they were. A player who isn't in this
 * phone's roster (an imported match, a typed-in name) keeps the name stored in the match.
 */
export type RosterPlayers = readonly Pick<ScoringPlayer, "id" | "name">[];

/** The current roster name for a match's player id, else the name stored in the match. */
export function playerName(match: Pick<Match, "players">, roster: RosterPlayers, id: string | null | undefined): string | null {
  if (!id) return null;
  const current = roster.find((p) => p.id === id)?.name?.trim();
  return current || match.players.find((p) => p.id === id)?.name || null;
}

/**
 * A copy of the match for display and exports, with each player's current roster name. Only
 * `players[].name` differs; events and config are shared, untouched. Never save the result.
 */
export function withRosterNames<M extends Match>(match: M, roster: RosterPlayers): M {
  let changed = false;
  const players = match.players.map((p) => {
    const name = playerName(match, roster, p.id) ?? p.name;
    if (name === p.name) return p;
    changed = true;
    return { ...p, name };
  });
  return changed ? { ...match, players } : match;
}
