import type { SqlDriver } from "./teamRepository";
/** Caller holds an exclusive transaction; returns video paths to remove only after commit. */
export async function removeAccountData(
  db: SqlDriver,
  accountId: string,
  last: boolean,
): Promise<string[]> {
  if (!accountId) throw new Error("Choose an account to delete.");
  const uris: string[] = [];
  const removedSessions = new Set<string>();
  const retainedVideos = new Set<string>();
  await db.run(
    "CREATE TABLE IF NOT EXISTS mobile_video_deletion_queue(uri TEXT PRIMARY KEY,ownerAccountId TEXT NOT NULL)",
  );
  for (const row of await db.all<{ id: string; payload: string }>(
    "SELECT id,payload FROM mobile_sessions",
  )) {
    const s = JSON.parse(row.payload);
    if (last || s.ownerAccountId === accountId) {
      removedSessions.add(row.id);
      if (typeof s.videoUri === "string") uris.push(s.videoUri);
      await db.run("DELETE FROM mobile_sessions WHERE id=?", row.id);
    } else if (typeof s.videoUri === "string") retainedVideos.add(s.videoUri);
  }
  for (const d of await db.all<{
    id: string;
    videoUri: string;
    ownerAccountId: string;
  }>("SELECT id,videoUri,ownerAccountId FROM mobile_video_drafts")) {
    if (last || d.ownerAccountId === accountId) {
      uris.push(d.videoUri);
      await db.run("DELETE FROM mobile_video_drafts WHERE id=?", d.id);
    } else retainedVideos.add(d.videoUri);
  }
  const existingTables = new Set(
    (
      await db.all<{ name: string }>(
        "SELECT name FROM sqlite_master WHERE type='table'",
      )
    ).map((row) => row.name),
  );
  if (!last && existingTables.has("mobile_backups")) {
    for (const row of await db.all<{ id: string | number; payload: string }>(
      "SELECT id,payload FROM mobile_backups",
    )) {
      const backup = JSON.parse(row.payload);
      if (Array.isArray(backup.sessions)) {
        const kept = backup.sessions.filter(
          (session: { id?: string; ownerAccountId?: string }) =>
            session.ownerAccountId !== accountId &&
            !removedSessions.has(session.id ?? ""),
        );
        if (kept.length !== backup.sessions.length)
          await db.run(
            "UPDATE mobile_backups SET payload=? WHERE id=?",
            JSON.stringify({ ...backup, sessions: kept }),
            row.id,
          );
      }
    }
  }
  if (existingTables.has("mobile_speed_spells")) {
    for (const row of await db.all<{ id: string; payload: string }>(
      "SELECT id,payload FROM mobile_speed_spells",
    )) {
      if (removedSessions.has(JSON.parse(row.payload).sessionId))
        await db.run("DELETE FROM mobile_speed_spells WHERE id=?", row.id);
    }
  }
  if (existingTables.has("mobile_camera_clips")) {
    for (const id of removedSessions)
      await db.run("DELETE FROM mobile_camera_clips WHERE sessionId=?", id);
  }
  if (last) {
    for (const { name } of await db.all<{ name: string }>(
      "SELECT name FROM sqlite_master WHERE type='table'",
    )) {
      if (
        /^(mobile_|camera_)[a-z_]+$/.test(name) &&
        !["mobile_sync_accounts", "mobile_video_deletion_queue"].includes(name)
      )
        await db.run(`DELETE FROM "${name}"`);
    }
  }
  for (const uri of retainedVideos)
    await db.run("DELETE FROM mobile_video_deletion_queue WHERE uri=?", uri);
  for (const uri of uris.filter((uri) => !retainedVideos.has(uri)))
    await db.run(
      "INSERT INTO mobile_video_deletion_queue(uri,ownerAccountId) VALUES(?,?) ON CONFLICT(uri) DO NOTHING",
      uri,
      accountId,
    );
  return (
    await db.all<{ uri: string }>(
      last
        ? "SELECT uri FROM mobile_video_deletion_queue ORDER BY uri"
        : "SELECT uri FROM mobile_video_deletion_queue WHERE ownerAccountId=? ORDER BY uri",
      ...(last ? [] : [accountId]),
    )
  ).map((r) => r.uri);
}
