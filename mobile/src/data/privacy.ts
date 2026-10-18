import type { Match, ScoringPlayer } from "@crick-routes/core/src/scoring/types";
import type { SharePayload } from "@crick-routes/core/src/scoring/transfer";
import type { SqlDriver } from "./teamRepository";

/**
 * Junior privacy (cycle 4e, usability panel #10).
 *
 * A player can be marked "Junior (under 18)" on this phone. The share code, QR code, match or
 * team file, and PDF and CSV scorecards made on this phone then show that player by initials
 * only, and their practice clips ask before opening when the current profile isn't theirs.
 *
 * The flag is stored on this phone only: it isn't part of the match contract, backups or sync.
 * Live follow links already publish initials for every player (`syncProtocol.lineup`).
 *
 * Export code calls `privatiseMatch` / `privatisePayload` with `juniorIds()` (privacyStore.ts)
 * right before building its output. `shareScorecard` does this itself for PDFs.
 */

/** Strips Latin accents after NFKD ("José" → "Jose"); other scripts keep their marks. */
const latinMarks = /[̀-ͯ]/g;

/**
 * "Rohit Sharma" → "R S"; "Ana" → "A"; "Seán O'Brien" → "S O". At most three initials, so a
 * long name doesn't become identifying. Digits, emoji and punctuation are dropped. A name with
 * no letters becomes "Player".
 */
export function initialsOf(name: string): string {
  const letters = name
    .normalize("NFKD")
    .replace(latinMarks, "")
    .split(/[^\p{L}\p{M}']+/u)
    .map((w) => w.replace(/^['\p{M}]+/u, ""))
    .filter(Boolean)
    .slice(0, 3)
    .map((w) => Array.from(w)[0]!.toLocaleUpperCase());
  return letters.length ? letters.join(" ") : "Player";
}

/** The name to show outside the phone: initials for a junior, the name otherwise. */
export function publicName(
  player: Pick<ScoringPlayer, "id" | "name">,
  juniors: ReadonlySet<string>,
): string {
  return juniors.has(player.id) ? initialsOf(player.name) : player.name;
}

/** Players with juniors' names replaced by initials. Everything else is unchanged. */
export function privatisePlayers<T extends Pick<ScoringPlayer, "id" | "name">>(
  players: readonly T[],
  juniors: ReadonlySet<string>,
): T[] {
  return players.map((p) => (juniors.has(p.id) ? { ...p, name: initialsOf(p.name) } : p));
}

/**
 * A copy of a match for sharing: juniors appear by initials (player names are the only place a
 * match names a player). Ids, events, teams and scores are untouched, so the scorecard adds up.
 */
export function privatiseMatch<M extends Match>(match: M, juniors: ReadonlySet<string>): M {
  if (!match.players.some((p) => juniors.has(p.id))) return match;
  return { ...match, players: privatisePlayers(match.players, juniors) };
}

/** A share code or file payload (team, match or scoring handover) with juniors by initials. */
export function privatisePayload(payload: SharePayload, juniors: ReadonlySet<string>): SharePayload {
  return payload.kind === "team"
    ? { ...payload, players: privatisePlayers(payload.players, juniors) }
    : { ...payload, match: privatiseMatch(payload.match, juniors) };
}

/** Whether a practice clip should ask before opening: a junior's, seen from another profile. */
export function needsJuniorConfirm(
  batterId: string | undefined,
  juniors: ReadonlySet<string>,
  currentPlayerId: string | undefined,
): boolean {
  return !!batterId && juniors.has(batterId) && batterId !== currentPlayerId;
}

/** What the player screen says the junior switch does. Keep it true to the code above. */
export const juniorToggleCaption = "Shares, PDFs and follow links show initials only.";

/**
 * Who can see a live follow link, in plain words. It must match what `syncProtocol` publishes
 * and what `firebase/firestore.rules` lets a link read: the match document (team names, the
 * date, venue and format), the ball-by-ball events and the lineup, where every player's
 * `publicName` is their initials. Contact details are rejected by the rules; no video is sent.
 */
export const followAudience =
  "Who can follow this match: anyone who has the link, including people it's forwarded to, without signing in, for 6 days or until you turn it off. They see the score ball by ball, the team names, date and venue, and every player by initials only. No full names, contact details or videos.";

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
