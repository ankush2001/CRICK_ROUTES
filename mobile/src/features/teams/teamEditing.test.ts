import { describe, it, expect } from "vitest";
import { nextColour, playerErrors, suggestShortName, teamErrors } from "./teamEditing";

const team = (over: Partial<{ id: string; name: string; shortName: string; colorHex: string }>) => ({
  id: "t",
  name: "Aces",
  shortName: "ACE",
  colorHex: "#F97316",
  playerIDs: [],
  ...over,
});

describe("team editing", () => {
  it("names each problem on its field", () => {
    expect(teamErrors(team({ name: " " }), [])).toEqual({ name: "Give the team a name." });
    expect(teamErrors(team({ shortName: "" }), []).shortName).toMatch(/short name/);
    expect(teamErrors(team({ shortName: "A C" }), []).shortName).toMatch(/no spaces/);
    expect(teamErrors(team({ id: "new" }), [team({ id: "old" })]).name).toBe(
      "Another team already has this name.",
    );
    expect(teamErrors(team({}), [team({})])).toEqual({});
    expect(playerErrors({ id: "p", name: "  " }).name).toBe("Give the player a name.");
    expect(playerErrors({ id: "p", name: "Rohit Sharma" })).toEqual({});
  });
  it("picks the next unused colour", () => {
    expect(nextColour([])).toBe("#F97316");
    expect(nextColour([{ colorHex: "#f97316" }])).toBe("#38BDF8");
  });
  it("suggests a scoreboard short name", () => {
    expect(suggestShortName("Riverside Cricket Club")).toBe("RCC");
    expect(suggestShortName("Aces")).toBe("ACE");
    expect(suggestShortName("St. Mary's XI")).toBe("SMX");
  });
});
