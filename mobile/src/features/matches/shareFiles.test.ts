import { describe, it, expect } from "vitest";
import { fileSafe, matchDay, scorecardFileName } from "./shareFiles";

const match = (a: string, b: string, date = "2026-10-16T13:37:18.223Z") => ({
  teams: [{ name: a }, { name: b }] as never,
  config: { date } as never,
});

describe("scorecard file names", () => {
  it("reads like the match, never an id", () => {
    const name = scorecardFileName(match("Chennai Kings", "Mumbai Strikers"), "pdf");
    expect(name).toMatch(/^Chennai-Kings-v-Mumbai-Strikers-2026-10-1[67]\.pdf$/);
    expect(scorecardFileName(match("Aces", "Bees"), "csv")).toMatch(/^Aces-v-Bees-\d{4}-\d{2}-\d{2}\.csv$/);
  });
  it("strips characters files and chat apps choke on, keeping other scripts", () => {
    expect(fileSafe("  St. Mary's / C.C. (U-15)  ")).toBe("St-Mary-s-C-C-U-15");
    expect(fileSafe("मुंबई इंडियंस")).toBe("मुंबई-इंडियंस");
    expect(fileSafe("../../etc")).toBe("etc");
    expect(fileSafe("***")).toBe("Team");
    expect(fileSafe("A".repeat(80))).toHaveLength(40);
  });
  it("uses the local calendar day, and survives a bad date", () => {
    const d = new Date(2026, 9, 16, 21, 30); // 9:30 pm local
    expect(matchDay(d.toISOString())).toBe("2026-10-16");
    expect(matchDay("not a date")).toBe("undated");
  });
});
