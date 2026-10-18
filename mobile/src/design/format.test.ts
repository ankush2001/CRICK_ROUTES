import { describe, it, expect } from "vitest";
import { humanDate, humanDateLong, humanDateTime, humanTime, plural, sessionTitle } from "./format";

const now = new Date(2026, 9, 17, 12, 0);
const evening = new Date(2026, 9, 16, 19, 18);

describe("dates in words (panel #7)", () => {
  it("never shows ISO", () => {
    const iso = evening.toISOString();
    expect(humanDateTime(iso, now)).toBe("16 Oct, 7:18 pm");
    expect(humanDateTime(iso, now)).not.toMatch(/T\d|Z$|\d{4}-\d{2}/);
  });
  it("formats dates, times and long dates", () => {
    expect(humanDate(evening, now)).toBe("16 Oct");
    expect(humanDate(new Date(2025, 0, 3), now)).toBe("3 Jan 2025");
    expect(humanTime(new Date(2026, 0, 1, 0, 5))).toBe("12:05 am");
    expect(humanTime(new Date(2026, 0, 1, 12, 0))).toBe("12:00 pm");
    expect(humanDateLong(evening, now)).toBe("Friday 16 October");
    expect(humanDate(String(evening.getTime()), now)).toBe("16 Oct");
    expect(humanDate("not a date", now)).toBe("Unknown date");
  });
});

describe("plurals (panel #7)", () => {
  it("gets cricket counts right", () => {
    expect(plural(1, "four")).toBe("1 four");
    expect(plural(2, "four")).toBe("2 fours");
    expect(plural(1, "six")).toBe("1 six");
    expect(plural(3, "six")).toBe("3 sixes");
    expect(plural(1, "dismissal")).toBe("1 dismissal");
    expect(plural(0, "ball")).toBe("0 balls");
    expect(plural(2, "innings")).toBe("2 innings");
    expect(plural(2, "match")).toBe("2 matches");
    expect(plural(2, "person", "people")).toBe("2 people");
  });
});

describe("session titles", () => {
  it("rewrites old automatic titles and keeps typed ones", () => {
    expect(sessionTitle("NETS · 10/16/2026", "NETS", evening, now)).toBe("Nets · 16 Oct");
    expect(sessionTitle("BOWLING_MACHINE · 16/10/2026", "BOWLING_MACHINE", evening, now)).toBe("Bowling machine · 16 Oct");
    expect(sessionTitle("Tuesday nets with Ravi", "NETS", evening, now)).toBe("Tuesday nets with Ravi");
  });
});
