import type { Match, ScoringPlayer } from "@crick-routes/core/src/scoring/types";
import type { SqlDriver } from "./teamRepository";

/**
 * Junior privacy (cycle 4e, usability panel #10).
 *
 * A player can be marked "Junior (under 18)" on this phone. Anything that leaves the phone
 * (share codes, PDF and CSV scorecards, team shares) then shows that player by initials only,
 * and their practice videos ask before opening when someone else's profile is in use.
 *
 * The flag is device-local on purpose: it isn't part of the match contract, backups or sync,
 * so it never travels with the data it protects. Live follow links already publish initials for
 * everyone (`syncProtocol` sets `publicName: initials(...)`).
 *
 * Share code should call `privatiseMatch` / `privatisePlayers` with `juniorIds()` (privacyStore.ts)
 * right before building its output (Theo, 4d-share: PDF, CSV and image cards).
 */

/** "Rohit Sharma" → "R S"; "Ana" → "A". Letters only, so nothing else of the name leaks. */
export function initialsOf(name: string): string {
  const parts = name
    .normalize("NFKD")
    .replace(/[̀-ͯ]/g, "")
    .split(/[^\p{L}']+/u)
    .map((w) => w.replace(/^'+/, ""))
    .filter(Boolean);
  return parts.length ? parts.map((w) => w[0]!.toUpperCase()).join(" ") : "Player";
}

/** The name to show outside the phone: initials for a junior, the name otherwise. */
export function publicName(player: Pick<ScoringPlayer, "id" | "name">, juniors: ReadonlySet<string>): string {
  return juniors.has(player.id) ? initialsOf(player.name) : player.name;
}

/** Players with juniors' names replaced by initials (for team shares). */
export function privatisePlayers<T extends Pick<ScoringPlayer, "id" | "name">>(
  players: readonly T[],
  juniors: ReadonlySet<string>,
): T[] {
  return players.map((p) => (juniors.has(p.id) ? { ...p, name: initialsOf(p.name) } : p));
}

/**
 * A copy of a match for sharing: juniors appear by initials everywhere the match names them
 * (player list and roles stay; ids are unchanged so the scorecard still adds up).
 */
export function privatiseMatch(match: Match, juniors: ReadonlySet<string>): Match {
  if (!match.players.some((p) => juniors.has(p.id))) return match;
  return { ...match, players: privatisePlayers(match.players, juniors) };
}

/** Whether a practice video should ask before opening: a junior's, seen from another profile. */
export function needsJuniorConfirm(
  batterId: string | undefined,
  juniors: ReadonlySet<string>,
  currentPlayerId: string | undefined,
): boolean {
  return !!batterId && juniors.has(batterId) && batterId !== currentPlayerId;
}

export function privacyRepository(db: SqlDriver) {
  return {
    async initialize() {
      await db.run("CREATE TABLE IF NOT EXISTS mobile_junior_players(player_id TEXT PRIMARY KEY)");
    },
    async juniors(): Promise<Set<string>> {
      const rows = await db.all<{ player_id: string }>("SELECT player_id FROM mobile_junior_players");
      return new Set(rows.map((r) => r.player_id));
    },
    async setJunior(playerId: string, junior: boolean) {
      if (junior)
        await db.run("INSERT OR IGNORE INTO mobile_junior_players(player_id) VALUES(?)", playerId);
      else await db.run("DELETE FROM mobile_junior_players WHERE player_id=?", playerId);
    },
  };
}
