import { DatabaseSync } from "node:sqlite";
import { describe, it, expect } from "vitest";
import { record, replay } from "@crick-routes/core/src/scoring/match";
import { matchCSV } from "@crick-routes/core/src/scoring/csv";
import { scorecardHTML } from "@crick-routes/core/src/scoring/scorecard";
import { decodeShare, encodeShare } from "@crick-routes/core/src/scoring/transfer";
import { planFirstMatch } from "../features/onboarding/firstMatch";
import { withRosterNames } from "./playerNames";
import { initials, lineup } from "./syncProtocol";
import {
  followAudience,
  initialsOf,
  needsJuniorConfirm,
  privacyRepository,
  privatiseMatch,
  privatisePayload,
  privatisePlayers,
  publicName,
} from "./privacy";

function scoredMatch() {
  const plan = planFirstMatch({
    id: "m1",
    date: "2026-10-14T00:00:00Z",
    teamNames: ["Aces", "Bees"],
    overs: 2,
    playersPerSide: 3,
    format: "standard",
    playerNames: ["Aarav Sharma, Liam O'Neil", "Zed Khan, Beth Ross"],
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
  match = record(match, { type: "ball", batRuns: 1 });
  return { ...plan, match };
}

describe("initialsOf", () => {
  it.each([
    ["Rohit Sharma", "R S"],
    ["Ana", "A"],
    ["  ana  ", "A"],
    ["José Álvarez", "J A"],
    ["Zoë Ørsted", "Z Ø"],
    ["Seán O'Brien", "S O"],
    ["D'Souza", "D"],
    ["'Ace Hitter", "A H"],
    ["Mohammed bin Rashid Al Maktoum", "M B R"],
    ["Priya 🏏 Patel", "P P"],
    ["🏏🔥", "Player"],
    ["", "Player"],
    ["   ", "Player"],
    ["R2-D2", "R D"],
    ["रोहित शर्मा", "र श"],
    ["Mary-Jane Watson", "M J W"],
  ])("%j → %j", (name, initials) => {
    expect(initialsOf(name)).toBe(initials);
  });
  it("never contains more than the first letter of each word", () => {
    for (const name of ["Rohit Sharma", "José Álvarez", "Seán O'Brien"])
      for (const part of initialsOf(name).split(" ")) expect(Array.from(part)).toHaveLength(1);
  });
});

describe("privatising shares", () => {
  it("leaves ids, events, teams and scores unchanged, and only renames juniors", () => {
    const { match } = scoredMatch();
    const junior = match.players[0]!;
    const shared = privatiseMatch(match, new Set([junior.id]));
    expect(shared).not.toBe(match);
    expect(shared.players.map((p) => p.id)).toEqual(match.players.map((p) => p.id));
    expect(shared.players[0]!.name).toBe("A S");
    expect(shared.players.slice(1)).toEqual(match.players.slice(1));
    expect(shared.events).toBe(match.events);
    expect(shared.teams).toBe(match.teams);
    expect(shared.config).toBe(match.config);
    const [before, after] = [replay(match), replay(shared)];
    expect(after.innings[0]!.runs).toBe(before.innings[0]!.runs);
    expect(after.innings[0]!.batting).toEqual(before.innings[0]!.batting);
    // The stored match is never rewritten.
    expect(match.players[0]!.name).toBe("Aarav Sharma");
  });

  it("returns the same match when nobody in it is a junior", () => {
    const { match } = scoredMatch();
    expect(privatiseMatch(match, new Set(["someone-else"]))).toBe(match);
  });

  it("PDF and CSV scorecards show a junior by initials, after roster renames", () => {
    const { match, players } = scoredMatch();
    const junior = match.players[0]!;
    const roster = players.map((p) => (p.id === junior.id ? { ...p, name: "Aarav Kumar Sharma" } : p));
    const shared = privatiseMatch(withRosterNames(match, roster), new Set([junior.id]));
    for (const out of [scorecardHTML(shared), matchCSV(shared)]) {
      expect(out).not.toMatch(/Aarav|Sharma|Kumar/);
      expect(out).toContain("A K S");
      expect(out).toContain("Zed Khan");
    }
  });

  it("share codes for a match, a handover and a team carry initials for juniors", () => {
    const { match, teams, players } = scoredMatch();
    const juniors = new Set([match.players[0]!.id]);
    for (const payload of [
      { kind: "match" as const, match },
      { kind: "handover" as const, match, info: { issuedAt: "2026-10-14T00:00:00Z" } },
    ]) {
      const code = encodeShare(privatisePayload(payload, juniors), null);
      const back = decodeShare(code);
      if (back.kind === "team") throw new Error("expected a match");
      expect(back.match.players.find((p) => p.id === match.players[0]!.id)!.name).toBe("A S");
      expect(JSON.stringify(back)).not.toContain("Aarav");
    }
    const team = privatisePayload(
      { kind: "team", team: teams[0]!, players: players.filter((p) => teams[0]!.playerIDs.includes(p.id)) },
      juniors,
    );
    expect(JSON.stringify(decodeShare(encodeShare(team, null)))).not.toContain("Aarav");
  });

  it("publicName and privatisePlayers only touch juniors", () => {
    const juniors = new Set(["p1"]);
    expect(publicName({ id: "p1", name: "Aarav Sharma" }, juniors)).toBe("A S");
    expect(publicName({ id: "p2", name: "Zed Khan" }, juniors)).toBe("Zed Khan");
    const adult = { id: "p2", name: "Zed Khan", role: "bowler" };
    expect(privatisePlayers([{ id: "p1", name: "Aarav Sharma", role: "batter" }, adult], juniors)).toEqual([
      { id: "p1", name: "A S", role: "batter" },
      adult,
    ]);
  });
});

describe("the follow text matches what a follow link publishes", () => {
  it("every lineup name is initials, as the text says", () => {
    const { match } = scoredMatch();
    for (const p of Object.values(lineup(match))) {
      expect(p.publicName).toMatch(/^[A-Z]{1,3}$/);
      expect(p.nameConsent).toBe(false);
    }
    expect(followAudience).toMatch(/initials only/);
    expect(followAudience).toMatch(/6 days/);
    // The rules let anyone with the match id read it, so the text can't say "people you send it to".
    expect(followAudience).toMatch(/anyone who has the link, including people it's forwarded to/);
  });
  it("uses the same initials as PDFs and share codes", () => {
    for (const name of ["Rohit Sharma", "José Álvarez", "Seán O'Brien", "Mary-Jane Watson", "'Ace Hitter"])
      expect(initials(name)).toBe(initialsOf(name).replace(/ /g, ""));
  });
});

describe("practice clips ask first", () => {
  const juniors = new Set(["kid"]);
  it("asks for a junior's clip seen from another profile, or no profile", () => {
    expect(needsJuniorConfirm("kid", juniors, "coach")).toBe(true);
    expect(needsJuniorConfirm("kid", juniors, undefined)).toBe(true);
  });
  it("doesn't ask for the junior's own profile, adults, or unassigned clips", () => {
    expect(needsJuniorConfirm("kid", juniors, "kid")).toBe(false);
    expect(needsJuniorConfirm("adult", juniors, "coach")).toBe(false);
    expect(needsJuniorConfirm(undefined, juniors, "coach")).toBe(false);
  });
});

describe("the junior setting persists", () => {
  it("survives a reopen, and turns off again", async () => {
    const sql = new DatabaseSync(":memory:");
    const driver = {
      async run(s: string, ...p: (string | number)[]) {
        return sql.prepare(s).run(...p);
      },
      async all<T>(s: string, ...p: (string | number)[]) {
        return sql.prepare(s).all(...p) as T[];
      },
    };
    try {
      const first = privacyRepository(driver);
      await first.initialize();
      expect(await first.juniors()).toEqual(new Set());
      await first.setJunior("p1", true);
      await first.setJunior("p1", true);
      await first.setJunior("p2", true);
      const reopened = privacyRepository(driver);
      await reopened.initialize();
      expect(await reopened.juniors()).toEqual(new Set(["p1", "p2"]));
      await reopened.setJunior("p1", false);
      await reopened.setJunior("nobody", false);
      expect(await reopened.juniors()).toEqual(new Set(["p2"]));
    } finally {
      sql.close();
    }
  });
});
