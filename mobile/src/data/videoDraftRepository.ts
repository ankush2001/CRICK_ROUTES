import type { SqlDriver } from "./teamRepository";
export interface VideoDraft {
  id: string;
  videoUri: string;
  createdAt: string;
  ownerAccountId?: string;
}
export function videoDraftRepository(db: SqlDriver) {
  return {
    async initialize() {
      await db.run(
        "CREATE TABLE IF NOT EXISTS mobile_video_drafts(id TEXT PRIMARY KEY NOT NULL,videoUri TEXT NOT NULL,createdAt TEXT NOT NULL)",
      );
      const columns = await db.all<{ name: string }>(
        "PRAGMA table_info(mobile_video_drafts)",
      );
      if (!columns.some((c) => c.name === "ownerAccountId"))
        await db.run(
          "ALTER TABLE mobile_video_drafts ADD COLUMN ownerAccountId TEXT NOT NULL DEFAULT ''",
        );
    },
    async add(draft: VideoDraft) {
      if (!draft.id.trim() || !Number.isFinite(Date.parse(draft.createdAt)))
        throw new Error("Invalid recording metadata.");
      if (!draft.videoUri.startsWith("file://"))
        throw new Error("Recording must be a local file.");
      const rows = await db.all<{ id: string }>(
        "INSERT INTO mobile_video_drafts(id,videoUri,createdAt,ownerAccountId) VALUES(?,?,?,?) ON CONFLICT(id) DO NOTHING RETURNING id",
        draft.id,
        draft.videoUri,
        draft.createdAt,
        draft.ownerAccountId ?? "",
      );
      if (!rows.length) throw new Error("This recording already exists.");
      return draft;
    },
    async list() {
      return (
        await db.all<VideoDraft>(
          "SELECT id,videoUri,createdAt,ownerAccountId FROM mobile_video_drafts ORDER BY createdAt DESC",
        )
      ).map(({ ownerAccountId, ...d }) => ({
        ...d,
        ...(ownerAccountId ? { ownerAccountId } : {}),
      }));
    },
    async remove(id: string) {
      await db.run("DELETE FROM mobile_video_drafts WHERE id=?", id);
    },
  };
}
