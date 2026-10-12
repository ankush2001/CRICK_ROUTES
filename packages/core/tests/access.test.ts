import { it, expect } from "vitest";
import fixture from "../../../contract/scoring/fixtures/caught-strike-change.json";
import { decodeMatch } from "../src/scoring/match";
import { canScore } from "../src/scoring/access";
it("only lets the owner and named scorers edit owned matches and keeps guest matches usable", () => {
  const m = decodeMatch(fixture.match);
  expect(canScore(m, null)).toBe(true);
  m.config.ownerAccountID = "owner";
  m.config.scorerAccountIDs = ["scorer"];
  expect(canScore(m, null)).toBe(false);
  expect(canScore(m, { id: "other" })).toBe(false);
  expect(canScore(m, { id: "owner" })).toBe(true);
  expect(canScore(m, { id: "local", firebaseUID: "scorer" })).toBe(true);
  m.config.scorerAccountIDs = [];
  expect(canScore(m, { id: "local", firebaseUID: "scorer" })).toBe(false);
});

it("authorizes restored cloud owner and scorer identities without granting an unrelated account", () => {
  const m = decodeMatch(fixture.match);
  m.config.ownerAccountID = "cloud:owner";
  m.config.scorerAccountIDs = ["cloud:scorer"];
  expect(canScore(m, { id: "localOwner", firebaseUID: "owner" })).toBe(true);
  expect(canScore(m, { id: "localScorer", firebaseUID: "scorer" })).toBe(true);
  expect(canScore(m, { id: "other", firebaseUID: "unrelated" })).toBe(false);
  m.config.scorerAccountIDs = [];
  expect(canScore(m, { id: "localScorer", firebaseUID: "scorer" })).toBe(false);
});
