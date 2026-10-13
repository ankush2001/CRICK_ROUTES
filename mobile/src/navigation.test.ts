import { it, expect } from "vitest";
import { destinations, tabs } from "./navigation";
import { colors, spacing } from "./design/tokens";
import tokens from "../../design/tokens.json";
it("retains the five source destinations in the original tab order", () => {
  expect(destinations).toEqual(["Home", "Matches", "Analysis", "Teams", "Me"]);
  expect(tabs.map((t) => t.title)).toEqual([...destinations]);
});
it("reads the source tokens", () => {
  expect(colors.accent).toBe(tokens.color.accent.dark);
  expect(spacing).toEqual(tokens.spacing);
});
