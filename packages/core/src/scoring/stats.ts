import { type Match, type ScoringPlayer } from "./types";
import { reducerFor } from "./match";
export type FormatFilter = "standard" | "houseRules" | "all";
export type LeaderboardMetric =
  "runs" | "wickets" | "battingAverage" | "strikeRate" | "economy";
export function usesHouseRules(m: Match) {
  const r = m.config.houseRules;
  return (
    m.config.format === "box" ||
    m.config.format === "gully" ||
    (!!r &&
      (!!r.lastManStanding ||
        !!r.sideWall ||
        !!r.backWall ||
        !!r.roof ||
        r.rebowlNoBalls === false ||
        !!r.freeHit ||
        r.retireAt != null ||
        !!r.retiredCanReturn))
  );
}
export function careerStats(
  matches: readonly Match[],
  playerId: string,
  filter: FormatFilter = "standard",
) {
  const batting = {
    matches: 0,
    innings: 0,
    notOuts: 0,
    runs: 0,
    balls: 0,
    highest: 0,
    highestNotOut: false,
    fours: 0,
    sixes: 0,
    fifties: 0,
    hundreds: 0,
    ducks: 0,
    dismissals: 0,
    average: null as number | null,
    strikeRate: null as number | null,
  };
  const bowling = {
    innings: 0,
    legalBalls: 0,
    runsConceded: 0,
    wickets: 0,
    maidens: 0,
    fiveWicketHauls: 0,
    bestWickets: null as number | null,
    bestRuns: null as number | null,
    oversBowled: 0,
    average: null as number | null,
    economy: null as number | null,
    strikeRate: null as number | null,
  };
  const skipped: string[] = [];
  for (const match of matches) {
    if (filter !== "all" && usesHouseRules(match) !== (filter === "houseRules"))
      continue;
    let r;
    try {
      r = reducerFor(match);
    } catch {
      skipped.push(match.config.id);
      continue;
    }
    if (
      [match.config.teamA, match.config.teamB].some((id) =>
        r.plan.squads[id]?.includes(playerId),
      )
    )
      batting.matches++;
    for (const inn of r.snapshot().innings) {
      const b = inn.batting.find((p) => p.player === playerId);
      if (b) {
        batting.innings++;
        if (!b.out) batting.notOuts++;
        batting.runs += b.runs;
        batting.balls += b.balls;
        batting.fours += b.fours;
        batting.sixes += b.sixes;
        if (b.runs >= 100) batting.hundreds++;
        else if (b.runs >= 50) batting.fifties++;
        if (b.out && b.runs === 0) batting.ducks++;
        if (
          batting.innings === 1 ||
          b.runs > batting.highest ||
          (b.runs === batting.highest && !b.out)
        ) {
          batting.highest = b.runs;
          batting.highestNotOut = !b.out;
        }
      }
      const line = inn.bowling.find((p) => p.player === playerId);
      if (line && (line.legalBalls || line.wides || line.noBalls)) {
        bowling.innings++;
        bowling.legalBalls += line.legalBalls;
        bowling.runsConceded += line.runs;
        bowling.wickets += line.wickets;
        bowling.maidens += line.maidens;
        bowling.oversBowled +=
          line.legalBalls / (match.config.ballsPerOver ?? 6);
        if (line.wickets >= 5) bowling.fiveWicketHauls++;
        if (
          bowling.bestWickets === null ||
          line.wickets > bowling.bestWickets ||
          (line.wickets === bowling.bestWickets &&
            line.runs < bowling.bestRuns!)
        ) {
          bowling.bestWickets = line.wickets;
          bowling.bestRuns = line.runs;
        }
      }
    }
  }
  batting.dismissals = batting.innings - batting.notOuts;
  batting.average = batting.dismissals
    ? batting.runs / batting.dismissals
    : null;
  batting.strikeRate = batting.balls
    ? (batting.runs * 100) / batting.balls
    : null;
  bowling.average = bowling.wickets
    ? bowling.runsConceded / bowling.wickets
    : null;
  bowling.strikeRate = bowling.wickets
    ? bowling.legalBalls / bowling.wickets
    : null;
  bowling.economy = bowling.oversBowled
    ? bowling.runsConceded / bowling.oversBowled
    : null;
  return { batting, bowling, skippedMatchIds: skipped };
}
export function leaderboard(
  metric: LeaderboardMetric,
  players: readonly ScoringPlayer[],
  matches: readonly Match[],
  limit = 10,
  filter: FormatFilter = "standard",
) {
  const rows: { player: string; value: number; index: number }[] = [];
  players.forEach((p, index) => {
    const { batting: b, bowling: w } = careerStats(matches, p.id, filter);
    const value =
      metric === "runs"
        ? b.innings
          ? b.runs
          : null
        : metric === "wickets"
          ? w.innings
            ? w.wickets
            : null
          : metric === "battingAverage"
            ? b.innings >= 3
              ? b.average
              : null
            : metric === "strikeRate"
              ? b.innings >= 3
                ? b.strikeRate
                : null
              : w.legalBalls >= 30
                ? w.economy
                : null;
    if (value !== null) rows.push({ player: p.id, value, index });
  });
  return rows
    .sort(
      (a, b) =>
        (metric === "economy" ? a.value - b.value : b.value - a.value) ||
        a.index - b.index,
    )
    .slice(0, Math.max(0, limit))
    .map(({ player, value }) => ({ player, value }));
}
