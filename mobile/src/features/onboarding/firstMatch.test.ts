import { describe, it, expect } from "vitest";
import { replay } from "@crick-routes/core/src/scoring/match";
import { planFirstMatch, shortNameFor, splitNames } from "./firstMatch";

const base = {
  id: "m1",
  date: "2026-10-14T00:00:00Z",
  overs: 6,
  playersPerSide: 4,
  format: "standard" as const,
};

describe("guided first match", () => {
  it("makes short names that differ", () => {
    expect(shortNameFor("Riverside Cricket Club")).toBe("RCC");
    expect(shortNameFor("Aces")).toBe("ACE");
    expect(shortNameFor("Acers", "ACE")).toBe("AC2");
  });
  it("splits names on lines or commas", () => {
    expect(splitNames("Ravi\n Sam , Ana,,")).toEqual(["Ravi", "Sam", "Ana"]);
  });
  it("lets you score now and name players later", () => {
    const plan = planFirstMatch({ ...base, teamNames: ["Aces", "Bees"], playerNames: ["Ravi\nSam", ""] });
    expect(plan.teams.map((t) => t.shortName)).toEqual(["ACE", "BEE"]);
    expect(plan.players.map((p) => p.name)).toEqual([
      "Ravi",
      "Sam",
      "ACE Player 3",
      "ACE Player 4",
      "BEE Player 1",
      "BEE Player 2",
      "BEE Player 3",
      "BEE Player 4",
    ]);
    // The match uses the same player ids as the roster, so career records build up.
    expect(plan.match.players.map((p) => p.id)).toEqual(plan.players.map((p) => p.id));
    expect(plan.match.teams[0]!.playerIDs).toEqual(plan.teams[0]!.playerIDs);
    expect(replay(plan.match).prompt).toBe("toss");
  });
  it("fills in blank team names and rejects two the same", () => {
    expect(planFirstMatch({ ...base, teamNames: ["", ""], playerNames: ["", ""] }).teams.map((t) => t.name)).toEqual([
      "Home",
      "Away",
    ]);
    expect(() => planFirstMatch({ ...base, teamNames: ["Aces", "aces"], playerNames: ["", ""] })).toThrow(
      "different names",
    );
  });
});
