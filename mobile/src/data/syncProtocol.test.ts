import { describe, it, expect } from "vitest";
import fixture from "../../../contract/scoring/fixtures/correction-ball-edit.json";
import { decodeMatch } from "@crick-routes/core/src/scoring/match";
import {
  rosterDocumentID,
  diffEvents,
  applyOperation,
  eventPayload,
  matchDetails,
  matchSummary,
  initials,
  parseFollowID,
  followLink,
  followSnapshotState,
  rebuildCloudMatch,
} from "./syncProtocol";
const match = decodeMatch(fixture.match);
describe("cloud protocol", () => {
  it("represents append undo and old corrections without rewriting history", () => {
    for (const next of [
      match.events.slice(0, -1),
      [],
      [...match.events, { type: "swapStrike" as const }],
    ])
      expect(
        diffEvents(match.events, next).reduce(applyOperation, match.events),
      ).toEqual(next);
    expect(diffEvents(match.events, [])[0].kind).toBe("reset");
  });
  it("does not expose full corrector names or local account IDs", () => {
    const payload = eventPayload({
      kind: "append",
      event: {
        type: "correction",
        edit: "ball",
        target: 2,
        ball: { batRuns: 1 },
        at: "2026-10-12T00:00:00Z",
        by: "acc_secret",
        byName: "Ankush Choudhary",
      },
    });
    expect(payload.byName).toBe("AC");
    expect(payload.by).toBeUndefined();
    const d = matchDetails(
      {
        ...match,
        config: {
          ...match.config,
          ownerAccountID: "acc_secret",
          scorerAccountIDs: ["acc_other"],
        },
      },
      "uid",
    );
    expect(JSON.stringify(d)).not.toContain("acc_");
    expect(d.scorerAccountIDs).toEqual([]);
  });
  it("keeps junior public names safe for all scripts", () => {
    expect(initials("Ana-María López")).toBe("AML");
    expect(initials("अंकुश चौधरी")).toMatch(/^[A-Z]{1,3}$/);
    expect(initials("123")).toBe("X");
    // Always what the rules accept for a line-up publicName: ^[A-Z][A-Z. ]{0,5}$
    for (const name of [
      "'Ace Ventura",
      "O'Brien",
      "राहुल",
      "Zoë D'Souza",
      "  ",
      "a b c d e f g",
    ])
      expect(initials(name)).toMatch(/^[A-Z][A-Z. ]{0,5}$/);
    expect(initials("'Ace Ventura")).toBe("AV");
  });
  it("emits native/web summary contract with sequence tied to exact event prefix", () => {
    const s = matchSummary(match, 12);
    expect(s.seq).toBe(12);
    expect(s.innings[0].runs).toBeGreaterThanOrEqual(0);
    expect(s.innings[0].batters[0]).toHaveProperty("p");
  });
  it("accepts ids and native web follow links, rejects path injection", () => {
    const id = "AbCdEfGhIjKlMnOpQr12";
    expect(parseFollowID(id)).toBe(id);
    expect(parseFollowID("https://crick-routes.web.app/?m=" + id)).toBe(id);
    expect(() => parseFollowID("../users/foo")).toThrow();
  });
  it("reads old and new follow link shapes", () => {
    const id = "AbCdEfGhIjKlMnOpQr12";
    expect(
      parseFollowID("https://crick-routes-dev.web.app/follow?m=" + id),
    ).toBe(id);
    expect(parseFollowID("https://crick-routes-dev.web.app/m/" + id)).toBe(id);
    expect(parseFollowID("https://crick-routes-dev.web.app/?m=" + id)).toBe(id);
  });
  it("builds /follow links from the configured base URL or the project's site", () => {
    const id = "AbCdEfGhIjKlMnOpQr12";
    expect(followLink(id, null, "crick-routes-dev")).toBe(
      `https://crick-routes-dev.web.app/follow?m=${id}`,
    );
    expect(followLink(id, "https://crick-routes-dev.web.app/", "x")).toBe(
      `https://crick-routes-dev.web.app/follow?m=${id}`,
    );
    expect(followLink(id, "https://example.test/follow", "x")).toBe(
      `https://example.test/follow?m=${id}`,
    );
    expect(followLink(id, "  ", "proj")).toBe(
      `https://proj.web.app/follow?m=${id}`,
    );
    expect(() => followLink(id, "http://insecure.test", "x")).toThrow("https");
    expect(() => followLink(id, "https://x.test/?m=1", "x")).toThrow("https");
    expect(() => followLink(id, null, undefined)).toThrow("configured");
    expect(() => followLink("../users", null, "proj")).toThrow();
    // Round trip: the app's own Follow box reads what it shares.
    expect(parseFollowID(followLink(id, null, "proj"))).toBe(id);
  });
  it("tells an offline cache miss apart from a link that is gone", () => {
    expect(followSnapshotState(true, false)).toBe("match");
    expect(followSnapshotState(true, true)).toBe("offline");
    expect(followSnapshotState(false, true)).toBe("waiting");
    expect(followSnapshotState(false, false)).toBe("gone");
  });
  it("rejects a gapped cloud history instead of showing an incorrect score", () => {
    const d = { ...matchDetails(match, "owner"), lastSeq: 2 };
    expect(() =>
      rebuildCloudMatch(d, [], [{ seq: 2, type: "undo", payload: {} }]),
    ).toThrow("incomplete");
  });
});
it("does not collapse distinct local roster IDs into the same cloud document", () => {
  expect(rosterDocumentID("uid", "a/b")).not.toBe(
    rosterDocumentID("uid", "a-b"),
  );
  expect(rosterDocumentID("uid", "a/b")).not.toBe(
    rosterDocumentID("uid", "a%2Fb"),
  );
  expect(rosterDocumentID("uid", "a/b")).not.toContain("/");
  expect(() => rosterDocumentID("uid", "")).toThrow();
});
