import { describe, it, expect } from "vitest";
import { planFirstMatch } from "../onboarding/firstMatch";
import { planQuickMatch, renamePlayers, unnamedPlayers } from "./quickMatchPlan";

const base = { id: "q1", date: "2026-10-16T00:00:00Z", overs: 6, playersPerSide: 4 };
const empty = { teams: [], players: [] };

describe("quick match", () => {
  it("starts with placeholders for two new names, saved with the same ids as the match", () => {
    const q = planQuickMatch({ ...base, teamNames: ["Aces", "Bees"], roster: empty });
    expect(q.newTeams.map((t) => t.name)).toEqual(["Aces", "Bees"]);
    expect(q.newPlayers.map((p) => p.name)).toEqual([
      "ACE Player 1", "ACE Player 2", "ACE Player 3", "ACE Player 4",
      "BEE Player 1", "BEE Player 2", "BEE Player 3", "BEE Player 4",
    ]);
    expect(q.match.players.map((p) => p.id)).toEqual(q.newPlayers.map((p) => p.id));
    expect(q.match.config.oversPerInnings).toBe(6);
  });
  it("uses a saved team (and its batting order) when the name matches", () => {
    const saved = planFirstMatch({ ...base, id: "old", format: "standard", teamNames: ["Riverside", "Other"], playerNames: ["Ravi, Sam, Ann, Jo", ""] });
    const roster = { teams: saved.teams, players: saved.players };
    const q = planQuickMatch({ ...base, teamNames: ["riverside", "Visitors"], roster });
    expect(q.match.teams[0].id).toBe(saved.teams[0].id);
    expect(q.match.players.slice(0, 4).map((p) => p.name)).toEqual(["Ravi", "Sam", "Ann", "Jo"]);
    expect(q.newTeams.map((t) => t.name)).toEqual(["Visitors"]);
    expect(q.newPlayers).toHaveLength(4);
  });
  it("makes a new team when the saved one is too small", () => {
    const saved = planFirstMatch({ ...base, id: "old", playersPerSide: 2, format: "standard", teamNames: ["Riverside", "Other"], playerNames: ["", ""] });
    const q = planQuickMatch({ ...base, teamNames: ["Riverside", "Visitors"], roster: { teams: saved.teams, players: saved.players } });
    expect(q.newTeams).toHaveLength(2);
  });
  it("refuses two teams with the same name", () => {
    expect(() => planQuickMatch({ ...base, teamNames: ["Aces", "aces"], roster: empty })).toThrow();
  });
});

describe("name your players", () => {
  it("lists only the match's players still called by a placeholder, and renames them", () => {
    const q = planQuickMatch({ ...base, teamNames: ["Aces", "Bees"], roster: empty });
    const roster = renamePlayers(q.newPlayers, { [q.newPlayers[0].id]: "Kohli", [q.newPlayers[1].id]: "  " });
    expect(roster[0].name).toBe("Kohli");
    expect(roster[1].name).toBe("ACE Player 2");
    const left = unnamedPlayers(q.match, roster);
    expect(left).toHaveLength(7);
    expect(left.map((p) => p.id)).not.toContain(q.newPlayers[0].id);
    // A player not in the roster (typed into a match) isn't offered for renaming here.
    expect(unnamedPlayers(q.match, [])).toEqual([]);
  });
});
