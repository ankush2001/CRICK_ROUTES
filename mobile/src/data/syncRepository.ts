import { decodeMatch } from "@crick-routes/core/src/scoring/match";
import type { Match, MatchEvent } from "@crick-routes/core/src/scoring/types";
import type { SqlDriver } from "./teamRepository";
import type { RemoteOperation } from "./syncProtocol";
export interface PendingEvent {
  seq: number;
  op: RemoteOperation;
  clientEventID: string;
  summary: ReturnType<typeof import("./syncProtocol").matchSummary>;
}
export interface SyncRecord {
  uid: string;
  localId: string;
  cloudId: string;
  role: "owner" | "scorer";
  desired: Match;
  remoteEvents: MatchEvent[];
  seq: number;
  pending: PendingEvent | null;
  status: "pending" | "synced" | "failed" | "conflict";
  error: string | null;
  archives: { at: string; phone: Match; cloud: Match }[];
  revision: number;
}
export function syncRepository(db: SqlDriver) {
  async function get(uid: string, id: string): Promise<SyncRecord | null> {
    const [r] = await db.all<{ payload: string; revision: number }>(
      "SELECT payload,revision FROM mobile_sync WHERE uid=? AND localId=?",
      uid,
      id,
    );
    return r ? { ...JSON.parse(r.payload), revision: r.revision } : null;
  }
  async function write(r: SyncRecord) {
    const result = await db.all<{ revision: number }>(
      "UPDATE mobile_sync SET payload=?,revision=revision+1 WHERE uid=? AND localId=? AND revision=? RETURNING revision",
      JSON.stringify(r),
      r.uid,
      r.localId,
      r.revision,
    );
    if (!result.length) throw new Error("Sync state changed; retry.");
    return { ...r, revision: result[0].revision };
  }
  async function enqueue(
    uid: string,
    match: Match,
    cloudId: string,
    role: "owner" | "scorer" = "owner",
  ) {
    if (await isSuspended(uid))
      throw new Error(
        "Account deletion is pending. Cloud writes remain paused.",
      );
    const desired = decodeMatch(match);
    if (!uid || !/^[A-Za-z0-9]{12,40}$/.test(cloudId))
      throw new Error("Invalid sync identity");
    const existing = await get(uid, match.config.id);
    if (existing)
      return write({
        ...existing,
        desired,
        status: existing.status === "conflict" ? "conflict" : "pending",
        error: existing.status === "conflict" ? existing.error : null,
      });
    const value: Omit<SyncRecord, "revision"> = {
      uid,
      localId: desired.config.id,
      cloudId,
      role,
      desired,
      remoteEvents: [],
      seq: 0,
      pending: null,
      status: "pending",
      error: null,
      archives: [],
    };
    await db.run(
      "INSERT INTO mobile_sync(uid,localId,payload,revision) VALUES(?,?,?,1)",
      uid,
      desired.config.id,
      JSON.stringify(value),
    );
    return (await get(uid, desired.config.id))!;
  }
  async function isSuspended(uid: string) {
    return (
      (
        await db.all<{ status: string }>(
          "SELECT status FROM mobile_sync_accounts WHERE uid=?",
          uid,
        )
      ).length > 0
    );
  }
  return {
    isSuspended,
    async markDeleting(uid: string) {
      await db.run(
        "INSERT INTO mobile_sync_accounts(uid,status) VALUES(?, 'deleting') ON CONFLICT(uid) DO UPDATE SET status='deleting'",
        uid,
      );
    },
    async markDeleted(uid: string) {
      await db.run(
        "INSERT INTO mobile_sync_accounts(uid,status) VALUES(?, 'deleted') ON CONFLICT(uid) DO UPDATE SET status='deleted'",
        uid,
      );
    },
    async clearQueue(uid: string) {
      await db.run("DELETE FROM mobile_sync WHERE uid=?", uid);
    },
    async initialize() {
      await db.run(
        "CREATE TABLE IF NOT EXISTS mobile_sync_accounts(uid TEXT PRIMARY KEY NOT NULL,status TEXT NOT NULL)",
      );
      await db.run(
        "CREATE TABLE IF NOT EXISTS mobile_sync(uid TEXT NOT NULL,localId TEXT NOT NULL,payload TEXT NOT NULL,revision INTEGER NOT NULL,PRIMARY KEY(uid,localId))",
      );
      await db.run(
        "CREATE TABLE IF NOT EXISTS mobile_following(id TEXT PRIMARY KEY NOT NULL,title TEXT NOT NULL,addedAt TEXT NOT NULL)",
      );
    },
    get,
    async accountStatus(uid: string) {
      const [row] = await db.all<{ status: string }>(
        "SELECT status FROM mobile_sync_accounts WHERE uid=?",
        uid,
      );
      return row?.status ?? "active";
    },
    write,
    enqueue,
    async list(uid: string): Promise<SyncRecord[]> {
      return (
        await db.all<{ payload: string; revision: number }>(
          "SELECT payload,revision FROM mobile_sync WHERE uid=? ORDER BY localId",
          uid,
        )
      ).map((r) => ({ ...JSON.parse(r.payload), revision: r.revision }));
    },
    async adopt(
      uid: string,
      match: Match,
      cloudId: string,
      seq: number,
      role: "owner" | "scorer",
    ) {
      if (await get(uid, match.config.id))
        throw new Error("This cloud match is already linked on this phone.");
      const r = await enqueue(uid, match, cloudId, role);
      return write({ ...r, remoteEvents: match.events, seq, status: "synced" });
    },
    async resolve(
      uid: string,
      id: string,
      cloud: Match,
      seq: number,
      choice: "phone" | "cloud",
    ) {
      const r = await get(uid, id);
      if (!r) throw new Error("Sync record not found");
      if (cloud.config.id !== id || !Number.isSafeInteger(seq) || seq < 0)
        throw new Error("Invalid cloud copy");
      return write({
        ...r,
        desired: choice === "phone" ? r.desired : decodeMatch(cloud),
        remoteEvents: cloud.events,
        seq,
        pending: null,
        status: choice === "phone" ? "pending" : "synced",
        error: null,
        archives: [
          ...r.archives,
          { at: new Date().toISOString(), phone: r.desired, cloud },
        ],
      });
    },
    async backups(uid: string, id: string) {
      return (await get(uid, id))?.archives ?? [];
    },
    async follow(id: string, title: string) {
      await db.run(
        "INSERT INTO mobile_following(id,title,addedAt) VALUES(?,?,?) ON CONFLICT(id) DO UPDATE SET title=excluded.title",
        id,
        title,
        new Date().toISOString(),
      );
    },
    async following() {
      return db.all<{ id: string; title: string; addedAt: string }>(
        "SELECT id,title,addedAt FROM mobile_following ORDER BY addedAt DESC",
      );
    },
    async unfollow(id: string) {
      await db.run("DELETE FROM mobile_following WHERE id=?", id);
    },
  };
}
