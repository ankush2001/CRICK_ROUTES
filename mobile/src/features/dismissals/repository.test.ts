import { it, expect } from "vitest";
import { DatabaseSync } from "node:sqlite";
import fixture from "../../../../contract/scoring/fixtures/caught-strike-change.json";
import video from "../../../../contract/fixtures/session-ondevice-pose-ball.json";
import { decodeMatch, record } from "@crick-routes/core/src/scoring/match";
import { decodeAnalysis } from "@crick-routes/core/src/analysis";
import {
  dismissals,
  linkStatus,
} from "@crick-routes/core/src/scoring/dismissals";
import { matchRepository } from "../../data/matchRepository";
import { sessionRepository } from "../../data/sessionRepository";
import { dismissalRepository } from "./repository";
import type { SqlDriver } from "../../data/teamRepository";
it("guards roles and batter ownership, keeps links through corrections, and preserves unseen clips", async () => {
  const sql = new DatabaseSync(":memory:");
  const db: SqlDriver = {
    async run(s, ...p) {
      return sql.prepare(s).run(...p);
    },
    async all<T>(s: string, ...p: (string | number)[]) {
      return sql.prepare(s).all(...p) as T[];
    },
  };
  try {
    const matches = matchRepository(db),
      sessions = sessionRepository(db),
      repo = dismissalRepository(db, (fn) => fn(db));
    await matches.initialize();
    await sessions.initialize();
    await repo.initialize();
    const m = decodeMatch(fixture.match);
    m.config.ownerAccountID = "owner";
    await matches.save(m, 0);
    const d = dismissals(m)[0],
      result = decodeAnalysis(video);
    await sessions.save({
      id: result.sessionId,
      revision: 0,
      title: "Nets",
      result,
      batterId: d.batterID,
    });
    const clip = { sessionID: result.sessionId };
    const input = {
      key: d.key,
      batterID: d.batterID,
      shown: [clip],
      selected: [clip],
      expectedRevision: 0,
    };
    await expect(repo.save(input, { id: "viewer" })).rejects.toThrow("batter");
    const saved = await repo.save(input, { id: "owner" });
    expect(saved?.clips).toEqual([clip]);
    await expect(repo.save(input, { id: "owner" })).rejects.toThrow("changed");
    await expect(
      repo.save(
        {
          ...input,
          shown: [{ sessionID: "wrong" }],
          selected: [{ sessionID: "wrong" }],
          expectedRevision: 1,
        },
        { id: "owner" },
      ),
    ).rejects.toThrow("session");
    const swapped = record(m, {
      type: "correction",
      edit: "swapPlayers",
      player: "ben",
      with: "asha",
      at: "2026-10-12T00:00:00Z",
    });
    await matches.save(swapped, 1);
    expect(linkStatus((await repo.list(d.batterID))[0], swapped)).toBe(
      "batterChanged",
    );
    await expect(
      repo.save({ ...input, expectedRevision: 1 }, { id: "owner" }),
    ).rejects.toThrow("dismissal");
    expect((await repo.list(d.batterID))[0].clips).toEqual([clip]);
    await repo.remove((await repo.list(d.batterID))[0], { id: "owner" });
    expect(await repo.list(d.batterID)).toEqual([]);
  } finally {
    sql.close();
  }
});
