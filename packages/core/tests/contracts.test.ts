import { describe, it, expect } from "vitest";
import { readFileSync, readdirSync } from "node:fs";
import { validateContract } from "../src/contracts";
const base = new URL("../../../contract/", import.meta.url);
describe("shared contracts", () => {
  for (const [kind, directory] of [
    ["analysis", "fixtures/"],
    ["match", "scoring/fixtures/"],
  ] as const) {
    const folder = new URL(directory, base);
    for (const file of readdirSync(folder).filter((f) => f.endsWith(".json"))) {
      it(`accepts ${kind}: ${file}`, () => {
        const data = JSON.parse(readFileSync(new URL(file, folder), "utf8"));
        expect(
          validateContract(kind, kind === "match" ? data.match : data),
        ).toEqual({ valid: true });
      });
    }
  }
  it("rejects unknown/malformed inputs without coercing", () => {
    for (const value of [null, [], {}, { analysisVersion: "999" }])
      expect(validateContract("analysis", value).valid).toBe(false);
  });
  it("reports independent errors without mutating payloads", () => {
    const value = { config: "bad" };
    const copy = structuredClone(value);
    const result = validateContract("match", value);
    expect(result.valid).toBe(false);
    expect(value).toEqual(copy);
    if (!result.valid) expect(result.errors.length).toBeGreaterThan(0);
  });
});
