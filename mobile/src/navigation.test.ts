import { it, expect } from "vitest";
import { destinations } from "./navigation";
import { colors, spacing } from "./design/tokens";
import tokens from "../../design/tokens.json";
it("retains the five source destinations", () =>
  expect(destinations).toEqual(["Home", "Analysis", "Matches", "Teams", "Me"]));
it("reads the source tokens", () => {
  expect(colors.accent).toBe(tokens.color.accent.dark);
  expect(spacing).toEqual(tokens.spacing);
});
