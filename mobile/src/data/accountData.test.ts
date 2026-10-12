import { it, expect } from "vitest";
import { DatabaseSync } from "node:sqlite";
import { removeAccountData } from "./accountData";
it("preserves shared matches and other profiles sessions until the final profile is removed", async () => {
  const sql = new DatabaseSync(":memory:");
  const d = {
    async run(s: string, ...p: (string | number)[]) {
      return sql.prepare(s).run(...p);
    },
    async all<T>(s: string, ...p: (string | number)[]) {
      return sql.prepare(s).all(...p) as T[];
    },
  };
  try {
    for (const table of [
      "mobile_sessions",
      "mobile_matches",
      "mobile_backups",
      "mobile_roster",
      "mobile_sync_accounts",
      "mobile_speed_spells",
    ])
      sql.exec(`CREATE TABLE ${table}(id TEXT PRIMARY KEY,payload TEXT)`);
    sql.exec(
      "CREATE TABLE mobile_video_drafts(id TEXT PRIMARY KEY,videoUri TEXT,ownerAccountId TEXT);INSERT INTO mobile_video_drafts VALUES('pending','file:///Videos/pending.mp4','alice')",
    );
    for (const [id, owner] of [
      ["a", "alice"],
      ["b", "bob"],
      ["g", undefined],
    ] as [string, string | undefined][])
      sql.prepare("INSERT INTO mobile_sessions VALUES(?,?)").run(
        id,
        JSON.stringify({
          id,
          ownerAccountId: owner,
          videoUri: `file:///Videos/${id}.mp4`,
        }),
      );
    sql.exec(
      "INSERT INTO mobile_matches VALUES('m','{}');INSERT INTO mobile_roster VALUES('1','{}');INSERT INTO mobile_sync_accounts VALUES('deleted','{}')",
    );
    sql.exec(
      "CREATE TABLE mobile_camera_clips(sessionId TEXT PRIMARY KEY,payload TEXT);INSERT INTO mobile_camera_clips VALUES('a','{}'),('b','{}')",
    );
    sql
      .prepare("INSERT INTO mobile_speed_spells VALUES(?,?)")
      .run(
        "alice-spell",
        JSON.stringify({ sessionId: "a", live: [{ speedKph: 100 }] }),
      );
    sql
      .prepare("INSERT INTO mobile_speed_spells VALUES(?,?)")
      .run("bob-spell", JSON.stringify({ sessionId: "b", live: [] }));
    sql
      .prepare("INSERT INTO mobile_backups VALUES(?,?)")
      .run(
        "backup",
        JSON.stringify({
          format: "crick-routes-portable-v1",
          sessions: [
            { id: "a", ownerAccountId: "alice" },
            { id: "old-alice", ownerAccountId: "alice" },
            { id: "b", ownerAccountId: "bob" },
            { id: "guest" },
          ],
          matches: [{ id: "shared" }],
        }),
      );
    for (const [id, owner] of [
      ["a-shared", "alice"],
      ["b-shared", "bob"],
    ])
      sql
        .prepare("INSERT INTO mobile_sessions VALUES(?,?)")
        .run(
          id,
          JSON.stringify({
            id,
            ownerAccountId: owner,
            videoUri: "file:///Videos/shared.mp4",
          }),
        );
    expect(await removeAccountData(d, "alice", false)).toEqual([
      "file:///Videos/a.mp4",
      "file:///Videos/pending.mp4",
    ]);
    expect(
      (await d.all("SELECT id FROM mobile_sessions")).map((r: any) => r.id),
    ).toEqual(["b", "b-shared", "g"]);
    expect((await d.all("SELECT id FROM mobile_matches")).length).toBe(1);
    const backup = JSON.parse(
      (
        await d.all<{ payload: string }>("SELECT payload FROM mobile_backups")
      )[0].payload,
    );
    expect(backup.sessions.map((s: { id: string }) => s.id)).toEqual([
      "b",
      "guest",
    ]);
    expect(backup.matches).toEqual([{ id: "shared" }]);
    expect(await d.all("SELECT id FROM mobile_speed_spells")).toEqual([
      { id: "bob-spell" },
    ]);
    expect(await d.all("SELECT sessionId FROM mobile_camera_clips")).toEqual([
      { sessionId: "b" },
    ]);
    expect(await removeAccountData(d, "alice", false)).toEqual([
      "file:///Videos/a.mp4",
      "file:///Videos/pending.mp4",
    ]);
    await removeAccountData(d, "bob", true);
    expect(await d.all("SELECT id FROM mobile_matches")).toEqual([]);
    expect(await d.all("SELECT id FROM mobile_sessions")).toEqual([]);
    expect((await d.all("SELECT id FROM mobile_sync_accounts")).length).toBe(1);
  } finally {
    sql.close();
  }
});
