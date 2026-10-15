import { describe, it, expect } from "vitest";
import { record } from "@crick-routes/core/src/scoring/match";
import { matchCSV } from "@crick-routes/core/src/scoring/csv";
import { scorecardHTML } from "@crick-routes/core/src/scoring/scorecard";
import { planFirstMatch } from "../features/onboarding/firstMatch";
import { playerName, withRosterNames } from "./playerNames";

/** Mei's guided first match, with placeholders, toss, openers and a four. */
function firstMatch() {
  const plan = planFirstMatch({
    id: "m1",
    date: "2026-10-14T00:00:00Z",
    teamNames: ["Aces", "Bees"],
    overs: 2,
    playersPerSide: 3,
    format: "standard",
    playerNames: ["", "Zed"],
  });
  let match = record(plan.match, { type: "toss", winner: plan.teams[0].id, decision: "bat" });
  match = record(match, {
    type: "startInnings",
    batting: plan.teams[0].id,
    striker: plan.teams[0].playerIDs[0],
    nonStriker: plan.teams[0].playerIDs[1],
    bowler: plan.teams[1].playerIDs[0],
  });
  match = record(match, { type: "ball", batRuns: 4, isBoundary: true });
  return { ...plan, match };
}

describe("player names resolve from the roster at render time", () => {
  it("first-match placeholders share ids between the roster and the match", () => {
    const { players, match } = firstMatch();
    expect(match.players.map((p) => p.id)).toEqual(players.map((p) => p.id));
    expect(match.players.map((p) => p.name)).toEqual(players.map((p) => p.name));
    expect(match.players[0].name).toBe("ACE Player 1");
  });

  it("shows a renamed roster player in a past match, its scorecard and its exports", () => {
    const { players, match } = firstMatch();
    const roster = players.map((p) => (p.name === "ACE Player 1" ? { ...p, name: "Kohli" } : p));
    const before = JSON.stringify(match);
    const shown = withRosterNames(match, roster);
    expect(playerName(match, roster, players[0].id)).toBe("Kohli");
    expect(shown.players[0].name).toBe("Kohli");
    expect(matchCSV(shown)).toContain("Kohli");
    expect(matchCSV(shown)).not.toContain("ACE Player 1");
    expect(scorecardHTML(shown)).toContain("Kohli");
    // Non-destructive: the stored match, events included, is byte-identical.
    expect(JSON.stringify(match)).toBe(before);
    expect(shown.events).toBe(match.events);
  });

  it("keeps the stored name for a player who isn't in the roster", () => {
    const { match } = firstMatch();
    const zed = match.players.find((p) => p.name === "Zed")!;
    expect(playerName(match, [], zed.id)).toBe("Zed");
    expect(withRosterNames(match, [])).toBe(match);
    // A blank roster name never blanks the match.
    expect(playerName(match, [{ id: zed.id, name: "  " }], zed.id)).toBe("Zed");
    expect(playerName(match, [], "nobody")).toBeNull();
  });
});
