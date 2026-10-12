import { it, expect } from "vitest";
import fixture from "../../../contract/scoring/fixtures/correction-ball-edit.json";
import {
  decodeMatch,
  record,
  replay,
  undo,
  deliveries,
  type Match,
  type MatchEvent,
} from "../src/scoring/match";
function started(): Match {
  const m = decodeMatch(fixture.match);
  return { ...m, events: m.events.slice(0, 2) };
}
it("rejects a semantically unchanged correction with omitted default fields", () => {
  const m = record(started(), { type: "ball" });
  expect(() =>
    record(m, {
      type: "correction",
      edit: "ball",
      target: 2,
      ball: { batRuns: 0 },
      at: "2026-10-12T00:00:00Z",
    }),
  ).toThrowError(
    expect.objectContaining({ code: "invalidCorrection.noChange" }),
  );
});
it("rejects invalid wickets without mutation", () => {
  const m = started(),
    before = JSON.stringify(m);
  expect(() =>
    record(m, {
      type: "ball",
      extra: "wide",
      wicket: { kind: "caught", batter: "asha" },
    }),
  ).toThrowError(expect.objectContaining({ code: "invalidBall" }));
  expect(JSON.stringify(m)).toBe(before);
});
it("odd-to-even correction preserves later batter attribution and undo restores it", () => {
  let m = record(started(), { type: "ball", batRuns: 1 });
  m = record(m, { type: "ball", batRuns: 4, isBoundary: true });
  const before = replay(m);
  const n = record(m, {
    type: "correction",
    edit: "ball",
    target: 2,
    ball: { batRuns: 2 },
    at: "2026-10-12T00:00:00Z",
  });
  expect(deliveries(n).map((d) => d.striker)).toEqual(["asha", "ben"]);
  expect(replay(undo(n))).toEqual(before);
  expect(m.events).toHaveLength(4);
});
it("seeded match replay survives every serialized prefix and undo", () => {
  let seed = 9271;
  const random = () => {
    seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
    return seed / 2 ** 32;
  };
  for (let game = 0; game < 12; game++) {
    let m = started();
    for (let j = 0; j < 30; j++) {
      const state = replay(m);
      if (state.prompt === "openers" || state.prompt === "matchOver") break;
      const event: MatchEvent =
        state.prompt === "newBowler"
          ? { type: "newBowler", player: state.eligibleBowlers[0] }
          : { type: "ball", batRuns: Math.floor(random() * 4) };
      const before = replay(m);
      m = record(m, event);
      expect(replay(decodeMatch(JSON.parse(JSON.stringify(m))))).toEqual(
        replay(m),
      );
      expect(replay(undo(m))).toEqual(before);
    }
  }
});
