import { it, expect } from "vitest";
import { receiveSharedMatch } from "./shareAccess";
import { canScore } from "@crick-routes/core/src/scoring/access";
import { decodeMatch } from "@crick-routes/core/src/scoring/match";
import fixture from "../../../contract/scoring/fixtures/caught-strike-change.json";
it("keeps snapshots read only and grants handover scoring to the recipient profile", () => {
  const match = decodeMatch(fixture.match);
  match.config.ownerAccountID = "sender";
  const snapshot = receiveSharedMatch({ kind: "match", match }, "recipient");
  expect(snapshot.access).toBe("snapshot");
  const handover = receiveSharedMatch(
    {
      kind: "handover",
      match,
      info: { issuedAt: "2026-10-12", fromAccountID: "sender" },
    },
    "recipient",
  );
  expect(handover.access).toBe("editable");
  expect(canScore(handover.match, { id: "recipient" })).toBe(true);
  expect(canScore(handover.match, { id: "stranger" })).toBe(false);
  expect(match.config.scorerAccountIDs ?? []).not.toContain("recipient");
  expect(() =>
    receiveSharedMatch(
      { kind: "handover", match, info: { issuedAt: "2026-10-12" } },
      null,
    ),
  ).toThrow("profile");
});
