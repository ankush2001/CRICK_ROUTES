import { it, expect } from "vitest";
import fixture from "../../../../contract/scoring/fixtures/caught-strike-change.json";
import { decodeMatch, record } from "@crick-routes/core/src/scoring/match";
import { dismissals } from "@crick-routes/core/src/scoring/dismissals";
import { dismissalModel } from "./model";
it("keeps format counts honest and excludes corrected/orphan links from current counts", () => {
  const standard = decodeMatch(fixture.match),
    house = decodeMatch(fixture.match);
  house.config.id = "house";
  house.config.houseRules = { ...house.config.houseRules, freeHit: true };
  const d = dismissals(standard)[0],
    link = {
      key: d.key,
      batterID: d.batterID,
      kindWhenLinked: d.wicket.kind,
      clips: [{ sessionID: "missing" }],
      updatedAt: "2026-10-12T00:00:00Z",
    };
  expect(
    dismissalModel(d.batterID, [standard, house], [link], "standard"),
  ).toMatchObject({ total: 1, linkedCount: 1 });
  expect(
    dismissalModel(d.batterID, [standard, house], [link], "houseRules"),
  ).toMatchObject({ total: 1, linkedCount: 0 });
  expect(
    dismissalModel(d.batterID, [standard, house], [link], "all"),
  ).toMatchObject({ total: 2, linkedCount: 1 });
  const swapped = record(standard, {
    type: "correction",
    edit: "swapPlayers",
    player: "ben",
    with: "asha",
    at: "2026-10-12T00:00:00Z",
  });
  expect(
    dismissalModel(d.batterID, [swapped], [link], "standard").removed[0].status,
  ).toBe("batterChanged");
  expect(dismissalModel(d.batterID, [], [link], "standard")).toMatchObject({
    total: 0,
    linkedCount: 0,
    removed: [{ status: "matchRemoved" }],
  });
});
