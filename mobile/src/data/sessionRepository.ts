import {
  decodeAnalysis,
  type AnalysisResult,
} from "@crick-routes/core/src/analysis";
import type { SqlDriver } from "./teamRepository";
export interface Session {
  id: string;
  revision: number;
  title: string;
  result: AnalysisResult;
  videoUri?: string;
  batterId?: string;
  ownerAccountId?: string;
}
export function sessionRepository(db: SqlDriver) {
  const decode = (row: { payload: string; revision: number }): Session => {
    const data = JSON.parse(row.payload);
    return {
      ...data,
      result: decodeAnalysis(data.result),
      revision: row.revision,
    };
  };
  async function save(s: Session): Promise<Session> {
    const result = decodeAnalysis(s.result);
    if (
      s.id !== result.sessionId ||
      !s.title.trim() ||
      s.title.length > 160 ||
      !Number.isInteger(s.revision) ||
      s.revision < 0
    )
      throw new Error("Invalid session metadata.");
    if (s.videoUri && !s.videoUri.startsWith("file://"))
      throw new Error("Video must be a local file.");
    const data = {
      id: s.id,
      title: s.title,
      result,
      videoUri: s.videoUri,
      batterId: s.batterId,
      ownerAccountId: s.ownerAccountId,
    };
    const rows =
      s.revision === 0
        ? await db.all<{ revision: number }>(
            "INSERT INTO mobile_sessions(id,payload,revision) VALUES(?,?,1) ON CONFLICT(id) DO NOTHING RETURNING revision",
            s.id,
            JSON.stringify(data),
          )
        : await db.all<{ revision: number }>(
            "UPDATE mobile_sessions SET payload=?,revision=revision+1 WHERE id=? AND revision=? RETURNING revision",
            JSON.stringify(data),
            s.id,
            s.revision,
          );
    if (!rows.length)
      throw new Error(
        "This session changed or already exists. Reload before saving.",
      );
    return { ...data, revision: rows[0].revision };
  }
  return {
    async initialize() {
      await db.run(
        "CREATE TABLE IF NOT EXISTS mobile_sessions(id TEXT PRIMARY KEY NOT NULL,payload TEXT NOT NULL,revision INTEGER NOT NULL CHECK(revision>0))",
      );
    },
    save,
    async list(): Promise<Session[]> {
      return (
        await db.all<{ payload: string; revision: number }>(
          "SELECT payload,revision FROM mobile_sessions ORDER BY id",
        )
      )
        .map(decode)
        .sort(
          (a, b) =>
            Date.parse(b.result.createdAt) - Date.parse(a.result.createdAt),
        );
    },
    async importResult(
      input: unknown,
      ownerAccountId?: string,
    ): Promise<Session> {
      const result = decodeAnalysis(input);
      return save({
        id: result.sessionId,
        revision: 0,
        ownerAccountId,
        title: `${result.context.mode} · ${new Date(result.createdAt).toLocaleDateString()}`,
        result,
      });
    },
    async remove(id: string, revision: number) {
      const rows = await db.all<{ id: string }>(
        "DELETE FROM mobile_sessions WHERE id=? AND revision=? RETURNING id",
        id,
        revision,
      );
      if (!rows.length)
        throw new Error("This session changed. Reload before deleting.");
    },
  };
}
