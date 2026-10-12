import { describe, it, expect } from "vitest";
import { decodeLegacyBackupEnvelope } from "./legacyBackupFormat";
const fixture = {
  header: {
    format: 1,
    createdAt: "2026-10-12T00:00:00Z",
    reason: "manual",
    players: 1,
    teams: 0,
    matches: 0,
    fingerprint: "a430d84680aabd0b",
  },
  content: {
    players: [{ id: "unchanged-id", name: "Original player" }],
    teams: [],
    matches: [],
  },
};
describe("binary legacy backup boundary", () => {
  it("passes original identifiers to the conflict-safe importer", () => {
    expect(decodeLegacyBackupEnvelope(JSON.stringify(fixture))).toEqual(
      fixture.content,
    );
  });
  it("rejects missing records rather than accepting a partial backup", () => {
    expect(() =>
      decodeLegacyBackupEnvelope(
        JSON.stringify({
          ...fixture,
          content: { ...fixture.content, players: [] },
        }),
      ),
    ).toThrow(/counts/);
  });
  it("rejects unknown formats and invalid checksum metadata", () => {
    expect(() =>
      decodeLegacyBackupEnvelope(
        JSON.stringify({
          ...fixture,
          header: { ...fixture.header, format: 2 },
        }),
      ),
    ).toThrow(/header/);
    expect(() =>
      decodeLegacyBackupEnvelope(
        JSON.stringify({
          ...fixture,
          header: { ...fixture.header, fingerprint: "NaN" },
        }),
      ),
    ).toThrow(/header/);
  });
});
