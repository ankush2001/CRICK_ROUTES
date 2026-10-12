import type { SqlDriver } from "./teamRepository";
export interface VideoDraft {
  id: string;
  videoUri: string;
  createdAt: string;
}
export function videoDraftRepository(db: SqlDriver) {
  return {
    async initialize() {
      await db.run(
        "CREATE TABLE IF NOT EXISTS mobile_video_drafts(id TEXT PRIMARY KEY NOT NULL,videoUri TEXT NOT NULL,createdAt TEXT NOT NULL)",
      );
    },
    async add(draft: VideoDraft) {
      if (!draft.id.trim() || !Number.isFinite(Date.parse(draft.createdAt)))
        throw new Error("Invalid recording metadata.");
      if (!draft.videoUri.startsWith("file://"))
        throw new Error("Recording must be a local file.");
      const rows = await db.all<{ id: string }>(
        "INSERT INTO mobile_video_drafts(id,videoUri,createdAt) VALUES(?,?,?) ON CONFLICT(id) DO NOTHING RETURNING id",
        draft.id,
        draft.videoUri,
        draft.createdAt,
      );
      if (!rows.length) throw new Error("This recording already exists.");
      return draft;
    },
    async list() {
      return db.all<VideoDraft>(
        "SELECT id,videoUri,createdAt FROM mobile_video_drafts ORDER BY createdAt DESC",
      );
    },
    async remove(id: string) {
      await db.run("DELETE FROM mobile_video_drafts WHERE id=?", id);
    },
  };
}
