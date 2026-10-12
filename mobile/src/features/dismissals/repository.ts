import { canScore } from "@crick-routes/core/src/scoring/access";
import {
  dismissals,
  linkID,
  mergeClips,
  type DismissalLinkRecord,
  type DismissalKey,
  type NetClipRef,
} from "@crick-routes/core/src/scoring/dismissals";
import type { Account } from "../../data/authService";
import type { Transaction } from "../../data/backupRepository";
import type { SqlDriver } from "../../data/teamRepository";
import { matchRepository } from "../../data/matchRepository";
import { sessionRepository } from "../../data/sessionRepository";
export type LinkActor = Pick<Account, "id" | "firebaseUID" | "playerId"> | null;
export interface SavedDismissalLink extends DismissalLinkRecord {
  revision: number;
  createdBy: string | null;
}
export interface LinkSelection {
  key: DismissalKey;
  batterID: string;
  shown: NetClipRef[];
  selected: NetClipRef[];
  expectedRevision: number;
}
const clipID = (c: NetClipRef) => `${c.sessionID}/${c.deliveryID ?? ""}`;
/** Device-only evidence references; intentionally absent from match JSON, portable backups and sync. */
export function dismissalRepository(db: SqlDriver, transaction: Transaction) {
  async function get(driver: SqlDriver, id: string) {
    const [row] = await driver.all<{ payload: string; revision: number }>(
      "SELECT payload,revision FROM mobile_dismissal_links WHERE id=?",
      id,
    );
    return row
      ? ({
          ...JSON.parse(row.payload),
          revision: row.revision,
        } as SavedDismissalLink)
      : null;
  }
  return {
    async initialize() {
      await db.run(
        "CREATE TABLE IF NOT EXISTS mobile_dismissal_links(id TEXT PRIMARY KEY NOT NULL,batterID TEXT NOT NULL,payload TEXT NOT NULL,revision INTEGER NOT NULL)",
      );
    },
    async list(batterID: string): Promise<SavedDismissalLink[]> {
      return (
        await db.all<{ payload: string; revision: number }>(
          "SELECT payload,revision FROM mobile_dismissal_links WHERE batterID=? ORDER BY id",
          batterID,
        )
      )
        .map((r) => ({ ...JSON.parse(r.payload), revision: r.revision }))
        .sort((a, b) => b.updatedAt.localeCompare(a.updatedAt));
    },
    save(
      input: LinkSelection,
      actor: LinkActor,
    ): Promise<SavedDismissalLink | null> {
      return transaction(async (driver) => {
        if (
          !Number.isSafeInteger(input.key.eventIndex) ||
          input.key.eventIndex < 0 ||
          !Number.isSafeInteger(input.expectedRevision) ||
          input.expectedRevision < 0
        )
          throw Error("Invalid dismissal reference.");
        const stored = await matchRepository(driver).get(input.key.matchID),
          match = stored?.match,
          d = match
            ? dismissals(match).find(
                (d) =>
                  d.key.eventIndex === input.key.eventIndex &&
                  d.batterID === input.batterID,
              )
            : null;
        if (!match || !d)
          throw Error(
            "This dismissal changed or was removed. Reload the player profile.",
          );
        if (!canScore(match, actor) && actor?.playerId !== input.batterID)
          throw Error("Only the batter, owner or scorer may change links.");
        const id = linkID(input),
          existing = await get(driver, id);
        if ((existing?.revision ?? 0) !== input.expectedRevision)
          throw Error("Linked clips changed. Reload before saving.");
        const sessions = await sessionRepository(driver).list(),
          allowed = new Set(
            sessions
              .filter(
                (s) =>
                  s.batterId === input.batterID &&
                  s.result.context.mode !== "MATCH",
              )
              .flatMap((s) => [
                clipID({ sessionID: s.id }),
                ...s.result.deliveries
                  .filter((d) => d.reviewState !== "REJECTED")
                  .map((d) => clipID({ sessionID: s.id, deliveryID: d.id })),
              ]),
          );
        if (
          [...input.shown, ...input.selected].some(
            (c) => !allowed.has(clipID(c)),
          )
        )
          throw Error(
            "A selected session or ball is no longer linked to this batter.",
          );
        const merged = mergeClips(
            existing?.clips ?? [],
            input.shown,
            input.selected,
          ),
          clips = [...new Map(merged.map((c) => [clipID(c), c])).values()];
        if (!clips.length) {
          if (existing)
            await driver.run(
              "DELETE FROM mobile_dismissal_links WHERE id=?",
              id,
            );
          return null;
        }
        const value: SavedDismissalLink = {
          key: input.key,
          batterID: input.batterID,
          kindWhenLinked: d.wicket.kind,
          clips,
          updatedAt: new Date().toISOString(),
          revision: input.expectedRevision + 1,
          createdBy: existing?.createdBy ?? actor?.id ?? null,
        };
        await driver.run(
          "INSERT INTO mobile_dismissal_links(id,batterID,payload,revision) VALUES(?,?,?,?) ON CONFLICT(id) DO UPDATE SET payload=excluded.payload,revision=excluded.revision",
          id,
          input.batterID,
          JSON.stringify(value),
          value.revision,
        );
        return value;
      });
    },
    remove(record: SavedDismissalLink, actor: LinkActor) {
      return transaction(async (driver) => {
        const match = (await matchRepository(driver).get(record.key.matchID))
          ?.match;
        const permitted =
          actor?.playerId === record.batterID ||
          (match
            ? canScore(match, actor)
            : (record.createdBy ?? null) === (actor?.id ?? null));
        if (!permitted)
          throw Error(
            "Only the batter, owner or scorer may unlink these clips.",
          );
        const current = await get(driver, linkID(record));
        if (!current || current.revision !== record.revision)
          throw Error("Linked clips changed. Reload first.");
        await driver.run(
          "DELETE FROM mobile_dismissal_links WHERE id=?",
          linkID(record),
        );
      });
    },
  };
}
