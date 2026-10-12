import { it, expect } from "vitest";
import fixture from "../../../contract/scoring/fixtures/caught-strike-change.json";
import { decodeMatch, record } from "../src/scoring/match";
import { dismissals, linkStatus, mergeClips } from "../src/scoring/dismissals";
it("counts actual dismissals with wicket-keeper attribution and preserves clip ownership after corrections", () => {
  const m = decodeMatch(fixture.match);
  m.players.find((p) => p.id === "hana")!.role = "wicketKeeper";
  const rows = dismissals(m);
  expect(rows.map((r) => r.howOut)).toEqual(["caughtBehind", "caught"]);
  const first = rows[0],
    link = {
      key: first.key,
      batterID: first.batterID,
      kindWhenLinked: first.wicket.kind,
      clips: [],
      updatedAt: "2026-10-12T00:00:00Z",
    };
  expect(linkStatus(link, m)).toBe("current");
  expect(linkStatus(link, null)).toBe("matchRemoved");
  const swapped = record(m, {
    type: "correction",
    edit: "swapPlayers",
    player: "ben",
    with: "asha",
    at: "2026-10-12T00:00:00Z",
  });
  expect(linkStatus(link, swapped)).toBe("batterChanged");
  expect(link.batterID).toBe("ben");
});
it("retains unavailable clips when editing visible selections", () => {
  const missing = { sessionID: "missing" },
    shown = { sessionID: "visible", deliveryID: "d1" },
    newOne = { sessionID: "new" };
  expect(mergeClips([missing, shown], [shown, newOne], [newOne])).toEqual([
    missing,
    newOne,
  ]);
});
