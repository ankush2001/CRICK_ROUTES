import {
  type Match,
  type MatchState,
  type Innings,
  type Ball,
  type BatterLine,
  type BowlerLine,
  type MatchEvent,
  type Delivery,
  normalBall,
  retirement,
  runsRun,
  clone,
  reject,
} from "./types";
import { type Plan, type Step } from "./plan";
export const oversText = (balls: number, bpo: number) =>
  `${Math.floor(balls / bpo)}.${balls % bpo}`;
const credits = (kind: string) =>
  ["bowled", "caught", "lbw", "stumped", "hitWicket"].includes(kind);
class Builder {
  striker: string | null = null;
  nonStriker: string | null = null;
  bowler: string | null = null;
  needsBatter = false;
  needsBowler = false;
  freeHit = false;
  lastManStanding = false;
  endedEarly = false;
  previous = new Set<string>();
  current = new Set<string>();
  conceded = 0;
  returned = new Set<string>();
  constructor(
    public state: Innings,
    public squad: string[],
    public field: string[],
    public returnAllowed: boolean,
  ) {}
  line(p: string) {
    return this.state.batting.find((b) => b.player === p);
  }
  bowlerLine(p: string) {
    return this.state.bowling.find((b) => b.player === p);
  }
  fresh() {
    return this.squad.filter((p) => !this.line(p));
  }
  at(p: string) {
    return p === this.striker || p === this.nonStriker;
  }
  yet() {
    const fresh = this.fresh();
    return fresh.length || !this.returnAllowed
      ? fresh
      : this.state.batting
          .filter((b) => b.retiredAtCap && !this.at(b.player))
          .map((b) => b.player);
  }
  add(p: string) {
    this.state.batting.push({
      player: p,
      runs: 0,
      balls: 0,
      fours: 0,
      sixes: 0,
      out: false,
      dismissal: null,
      fielder: null,
      dismissedBy: null,
      retiredHurt: false,
      retiredAtCap: false,
      strikeRate: null,
    });
  }
  bowling(p: string) {
    let b = this.bowlerLine(p);
    if (!b) {
      b = {
        player: p,
        legalBalls: 0,
        maidens: 0,
        runs: 0,
        wickets: 0,
        wides: 0,
        noBalls: 0,
        oversText: "0.0",
        economy: null,
      };
      this.state.bowling.push(b);
    }
    return b;
  }
  swap() {
    if (!this.lastManStanding)
      [this.striker, this.nonStriker] = [this.nonStriker, this.striker];
  }
  vacate(p: string) {
    if (this.striker === p) this.striker = null;
    else if (this.nonStriker === p) this.nonStriker = null;
  }
  dismiss(w: NonNullable<Ball["wicket"]>, bowler: string | null) {
    const s = this.state;
    s.wickets++;
    const b = this.line(w.batter)!;
    b.out = true;
    b.dismissal = w.kind;
    b.fielder = w.fielder ?? null;
    b.dismissedBy = bowler;
    if (bowler) this.bowling(bowler).wickets++;
    s.fallOfWickets.push({
      wicketNumber: s.wickets,
      runs: s.runs,
      ballsIntoInnings: s.legalBalls,
      batter: w.batter,
    });
    this.vacate(w.batter);
    this.needsBatter = true;
  }
}
export class Reducer {
  innings: Builder[] = [];
  result: string | null = null;
  toss: { winner: string; decision: "bat" | "bowl" } | null = null;
  trace: Delivery[] = [];
  source = Infinity;
  constructor(
    public match: Match,
    public plan: Plan,
  ) {}
  get c() {
    return this.match.config;
  }
  get rules() {
    return this.c.houseRules ?? {};
  }
  get bpo() {
    return this.c.ballsPerOver ?? 6;
  }
  get maxBalls() {
    return this.c.oversPerInnings * this.bpo;
  }
  get allOut() {
    return this.c.playersPerSide - (this.rules.lastManStanding ? 0 : 1);
  }
  get live() {
    const inn = this.innings.at(-1);
    return inn && !inn.state.isComplete ? inn : null;
  }
  other(team: string) {
    return team === this.c.teamA ? this.c.teamB : this.c.teamA;
  }
  nextOver(inn: Builder) {
    return !inn.state.overs.length || inn.state.overs.at(-1)!.isComplete
      ? inn.state.overs.length + 1
      : inn.state.overs.length;
  }
  corrected(i: number, o: number) {
    const entry = this.plan.overBowlers[`${i}:${o}`];
    return entry && this.source < entry.before ? entry.bowler : null;
  }
  exceeds(p: string, inn: Builder, one = false) {
    return (
      this.c.maxOversPerBowler != null &&
      (inn.bowlerLine(p)?.legalBalls ?? 0) +
        (one ? 1 : this.bpo - (inn.state.legalBalls % this.bpo)) >
        this.c.maxOversPerBowler * this.bpo
    );
  }
  checkBowler(p: string, inn: Builder, one = false) {
    if (!inn.field.includes(p)) reject("unknownPlayer");
    if (inn.previous.has(p)) reject("bowlerCannotBowlConsecutiveOvers");
    if (this.exceeds(p, inn, one)) reject("bowlerOverLimit");
  }
  counts(b: Ball) {
    return (
      b.extra !== "wide" &&
      (b.extra !== "noBall" || this.rules.rebowlNoBalls === false)
    );
  }
  applyStep(step: Step) {
    this.source = step.source;
    try {
      const e = step.event;
      if (e.type !== "ball") {
        this.apply(e);
        return;
      }
      if (this.result) reject("matchOver");
      const inn = this.live;
      if (!inn || inn.needsBatter) reject("notExpected");
      const i = this.innings.length - 1;
      let restore: string | null = null,
        swapped = false;
      if (!retirement(e)) {
        if (inn.needsBowler || !inn.bowler) reject("notExpected");
        if (step.bowler && step.bowler !== inn.bowler) {
          this.checkBowler(step.bowler, inn, true);
          restore = inn.bowler;
          inn.bowler = step.bowler;
        }
        if (step.striker && step.striker !== inn.striker) {
          if (step.striker !== inn.nonStriker)
            reject("invalidCorrection.playerNotBatting");
          inn.swap();
          swapped = true;
        }
      }
      const striker = retirement(e) ? e.wicket!.batter : inn.striker!;
      const over = Math.floor(inn.state.legalBalls / this.bpo) + 1;
      this.trace.push({
        eventIndex: step.source,
        innings: i,
        over,
        label: `${Math.floor(inn.state.legalBalls / this.bpo)}.${(inn.state.legalBalls % this.bpo) + 1}`,
        ball: clone(e),
        striker,
        nonStriker: striker === inn.striker ? inn.nonStriker : inn.striker,
        bowler: inn.bowler,
        isEdited: !!step.edited || !!this.corrected(i, over),
      });
      this.apply(e);
      if (!retirement(e) && this.live === inn) {
        if (swapped !== !!step.keepEnds) inn.swap();
        if (restore && inn.bowler && !inn.needsBowler) inn.bowler = restore;
      }
      if (step.newBatter && this.live === inn && inn.needsBatter)
        this.apply({ type: "newBatter", player: step.newBatter });
    } finally {
      this.source = Infinity;
    }
  }
  apply(e: MatchEvent) {
    if (this.result) reject("matchOver");
    let inn = this.live;
    switch (e.type) {
      case "toss":
        if (
          this.toss ||
          this.innings.length ||
          ![this.c.teamA, this.c.teamB].includes(e.winner)
        )
          reject("notExpected");
        this.toss = { winner: e.winner, decision: e.decision };
        return;
      case "startInnings": {
        if (
          this.innings.length >= 2 ||
          inn ||
          ![this.c.teamA, this.c.teamB].includes(e.batting) ||
          this.c.teamA === this.c.teamB
        )
          reject("notExpected");
        const first = this.innings[0];
        if (first && e.batting !== first.state.bowlingTeam)
          reject("notExpected");
        if (
          !first &&
          this.toss &&
          e.batting !==
            (this.toss.decision === "bat"
              ? this.toss.winner
              : this.other(this.toss.winner))
        )
          reject("notExpected");
        const squad = this.plan.squads[e.batting] ?? [],
          field = this.plan.squads[this.other(e.batting)] ?? [];
        const bowler = this.corrected(this.innings.length, 1) ?? e.bowler;
        if (
          !squad.includes(e.striker) ||
          !squad.includes(e.nonStriker) ||
          !field.includes(bowler)
        )
          reject("unknownPlayer");
        if (e.striker === e.nonStriker) reject("notExpected");
        inn = new Builder(
          {
            battingTeam: e.batting,
            bowlingTeam: this.other(e.batting),
            runs: 0,
            wickets: 0,
            legalBalls: 0,
            extras: { wides: 0, noBalls: 0, byes: 0, legByes: 0, total: 0 },
            batting: [],
            bowling: [],
            fallOfWickets: [],
            overs: [],
            target: first ? first.state.runs + 1 : null,
            isComplete: false,
            oversText: "0.0",
            runRate: null,
            requiredRunRate: null,
            runsNeeded: null,
            battingOrder: [],
            bowlingOrder: [],
          },
          squad,
          field,
          !!this.rules.retiredCanReturn,
        );
        this.checkBowler(bowler, inn);
        inn.add(e.striker);
        inn.add(e.nonStriker);
        inn.striker = e.striker;
        inn.nonStriker = e.nonStriker;
        inn.bowler = bowler;
        this.innings.push(inn);
        return;
      }
      case "ball":
        if (!inn || inn.needsBatter) reject("notExpected");
        if (!retirement(e) && (inn.needsBowler || !inn.bowler))
          reject("notExpected");
        this.validate(e, inn);
        if (retirement(e)) inn.dismiss(e.wicket!, null);
        else this.deliver(e, inn);
        this.closeIfOver(inn);
        return;
      case "newBatter": {
        if (!inn || !inn.needsBatter) reject("notExpected");
        if (!inn.squad.includes(e.player)) reject("unknownPlayer");
        const line = inn.line(e.player);
        if (line) {
          if (!(
            inn.returnAllowed &&
            line.retiredAtCap &&
            !inn.at(e.player) &&
            !inn.fresh().length
          ))
            reject(line.out ? "playerAlreadyOut" : "notExpected");
          line.retiredAtCap = false;
          inn.returned.add(e.player);
        } else inn.add(e.player);
        if (!inn.striker) inn.striker = e.player;
        else inn.nonStriker = e.player;
        inn.needsBatter = !inn.striker || !inn.nonStriker;
        this.closeIfOver(inn);
        return;
      }
      case "newBowler": {
        if (!inn || inn.needsBatter) reject("notExpected");
        const p =
          this.corrected(this.innings.length - 1, this.nextOver(inn)) ??
          e.player;
        if (!inn.needsBowler) {
          if (!inn.bowler) reject("notExpected");
          if (inn.bowler === p) {
            if (p !== e.player) return;
            reject("notExpected");
          }
        }
        this.checkBowler(p, inn);
        inn.bowler = p;
        inn.needsBowler = false;
        return;
      }
      case "retiredHurt":
        if (!inn || inn.needsBatter) reject("notExpected");
        if (!inn.squad.includes(e.player)) reject("unknownPlayer");
        if (inn.line(e.player)?.out) reject("playerAlreadyOut");
        if (!inn.at(e.player)) reject("notExpected");
        inn.line(e.player)!.retiredHurt = true;
        inn.vacate(e.player);
        inn.needsBatter = true;
        this.closeIfOver(inn);
        return;
      case "swapStrike":
        if (!inn || inn.lastManStanding) reject("notExpected");
        inn.swap();
        return;
      case "endInnings":
        if (!inn) reject("notExpected");
        inn.endedEarly = true;
        this.close(inn);
        return;
      default:
        reject("notExpected");
    }
  }
  validate(raw: Ball, inn: Builder) {
    const b = normalBall(raw),
      bad = () => reject("invalidBall");
    if (
      !Number.isSafeInteger(b.batRuns) ||
      !Number.isSafeInteger(b.extraRuns) ||
      b.batRuns < 0 ||
      b.extraRuns < 0
    )
      bad();
    if (!b.extra && b.extraRuns !== 0) bad();
    if (["wide", "bye", "legBye"].includes(b.extra ?? "") && b.batRuns !== 0)
      bad();
    if (b.isBoundary && b.batRuns !== 4 && b.batRuns !== 6) bad();
    if (b.wall) {
      const rule = this.rules[b.wall];
      if (
        !rule ||
        (b.extra && b.extra !== "noBall") ||
        b.isBoundary ||
        b.extraRuns !== 0
      )
        bad();
      if (rule!.out && !b.extra && !inn.freeHit) {
        if (
          b.wicket?.kind !== "caught" ||
          b.wicket.batter !== inn.striker ||
          b.batRuns !== 0
        )
          bad();
      } else if (b.wicket || b.batRuns !== (rule!.out ? 0 : (rule!.runs ?? 0)))
        bad();
    }
    const w = b.wicket;
    if (
      inn.freeHit &&
      w &&
      !retirement(b) &&
      !["runOut", "obstructingField"].includes(w.kind)
    )
      bad();
    if (!w) return;
    if (!inn.squad.includes(w.batter)) reject("unknownPlayer");
    if (inn.line(w.batter)?.out) reject("playerAlreadyOut");
    if (!inn.at(w.batter)) bad();
    if (w.fielder && !inn.field.includes(w.fielder)) reject("unknownPlayer");
    if (
      w.batter !== inn.striker &&
      !["runOut", "obstructingField", "retiredOut"].includes(w.kind)
    )
      bad();
    const noRuns = b.batRuns === 0 && b.extraRuns === 0 && !b.isBoundary;
    if (w.kind === "retiredOut") {
      if (!noRuns || b.extra) bad();
    } else if (["bowled", "caught", "lbw"].includes(w.kind)) {
      if (b.extra || !noRuns) bad();
    } else if (["stumped", "hitWicket"].includes(w.kind)) {
      if ((b.extra && b.extra !== "wide") || !noRuns) bad();
    } else if (b.isBoundary) bad();
  }
  deliver(raw: Ball, inn: Builder) {
    const b = normalBall(raw),
      s = inn.state,
      bowler = inn.bowler!,
      facer = inn.striker!,
      counted = this.counts(b),
      wide = b.extra === "wide",
      nb = b.extra === "noBall";
    const penalty = wide
        ? (this.c.wideRuns ?? 1)
        : nb
          ? (this.c.noBallRuns ?? 1)
          : 0,
      total = b.batRuns + b.extraRuns + penalty;
    if (!s.overs.length || s.overs.at(-1)!.isComplete)
      s.overs.push({
        number: s.overs.length + 1,
        bowler,
        runs: 0,
        wickets: 0,
        balls: [],
        isComplete: false,
        legalBalls: 0,
      });
    const over = s.overs.at(-1)!;
    inn.current.add(bowler);
    s.runs += total;
    if (wide) s.extras.wides += penalty + b.extraRuns;
    else if (nb) {
      s.extras.noBalls += penalty;
      s.extras.byes += b.extraRuns;
    } else if (b.extra === "bye") s.extras.byes += b.extraRuns;
    else if (b.extra === "legBye") s.extras.legByes += b.extraRuns;
    const batter = inn.line(facer)!;
    batter.runs += b.batRuns;
    if (!wide) batter.balls++;
    if (b.isBoundary && b.batRuns === 4) batter.fours++;
    if (b.isBoundary && b.batRuns === 6) batter.sixes++;
    const conceded =
        b.batRuns + (wide ? penalty + b.extraRuns : 0) + (nb ? penalty : 0),
      bowling = inn.bowling(bowler);
    bowling.runs += conceded;
    if (counted) bowling.legalBalls++;
    if (wide) bowling.wides++;
    if (nb) bowling.noBalls++;
    inn.conceded += conceded;
    if (counted) {
      s.legalBalls++;
      over.legalBalls++;
    }
    over.runs += total;
    over.balls.push(clone(b));
    if (runsRun(b) % 2 === 1) inn.swap();
    if (b.wicket) {
      inn.dismiss(b.wicket, credits(b.wicket.kind) ? bowler : null);
      over.wickets++;
    }
    const cap = this.rules.retireAt;
    if (
      cap != null &&
      !inn.lastManStanding &&
      inn.at(facer) &&
      !inn.returned.has(facer) &&
      batter.runs >= cap &&
      s.wickets < this.c.playersPerSide - 1 &&
      inn.fresh().length &&
      s.legalBalls < this.maxBalls &&
      !(s.target !== null && s.runs >= s.target)
    ) {
      batter.retiredAtCap = true;
      inn.vacate(facer);
      inn.needsBatter = true;
    }
    if (this.rules.freeHit) {
      if (nb) inn.freeHit = true;
      else if (!wide) inn.freeHit = false;
    }
    if (counted && s.legalBalls % this.bpo === 0) {
      over.isComplete = true;
      if (inn.current.size === 1 && inn.conceded === 0)
        inn.bowling(bowler).maidens++;
      inn.swap();
      inn.previous = inn.current;
      inn.current = new Set();
      inn.conceded = 0;
      inn.bowler = null;
      inn.needsBowler = true;
    }
  }
  closeIfOver(inn: Builder) {
    const s = inn.state;
    if (this.rules.lastManStanding && inn.needsBatter && !inn.lastManStanding) {
      const at = [inn.striker, inn.nonStriker].filter(
        (p): p is string => p !== null,
      );
      if (
        at.length === 1 &&
        s.wickets < this.allOut &&
        (s.wickets >= this.c.playersPerSide - 1 || !inn.yet().length)
      ) {
        inn.striker = at[0];
        inn.nonStriker = null;
        inn.needsBatter = false;
        inn.lastManStanding = true;
      }
    }
    if (
      s.wickets >= this.allOut ||
      s.legalBalls >= this.maxBalls ||
      (s.target !== null && s.runs >= s.target) ||
      (inn.needsBatter && !inn.yet().length)
    )
      this.close(inn);
  }
  close(inn: Builder) {
    inn.state.isComplete = true;
    inn.needsBatter = false;
    inn.needsBowler = false;
    inn.striker = null;
    inn.nonStriker = null;
    inn.bowler = null;
    if (this.innings.indexOf(inn) === 1) this.result = this.resultText();
  }
  resultText() {
    const first = this.innings[0].state,
      inn = this.innings[1],
      second = inn.state,
      target = second.target ?? first.runs + 1;
    const name = (id: string) =>
      this.match.teams.find((t) => t.id === id)?.name ?? id;
    const plural = (n: number, w: string) => `${n} ${w}${n === 1 ? "" : "s"}`;
    if (second.runs >= target) {
      const left = Math.max(0, this.maxBalls - second.legalBalls);
      return `${name(second.battingTeam)} won by ${plural(Math.max(0, this.allOut - second.wickets), "wicket")}${left ? ` (${plural(left, "ball")} left)` : ""}`;
    }
    if (inn.endedEarly) return "No result";
    if (second.runs === target - 1) return "Match tied";
    return `${name(first.battingTeam)} won by ${plural(target - 1 - second.runs, "run")}`;
  }
  snapshot(): MatchState {
    const innings = this.innings.map((inn) => {
      const s = clone(inn.state);
      if (inn.bowler && !s.bowling.some((b) => b.player === inn.bowler))
        s.bowling.push({
          player: inn.bowler,
          legalBalls: 0,
          maidens: 0,
          runs: 0,
          wickets: 0,
          wides: 0,
          noBalls: 0,
          oversText: "0.0",
          economy: null,
        });
      s.oversText = oversText(s.legalBalls, this.bpo);
      s.runRate = s.legalBalls ? (s.runs * this.bpo) / s.legalBalls : null;
      s.runsNeeded =
        s.target !== null && !s.isComplete
          ? Math.max(0, s.target - s.runs)
          : null;
      s.requiredRunRate =
        s.runsNeeded !== null && this.maxBalls > s.legalBalls
          ? (s.runsNeeded * this.bpo) / (this.maxBalls - s.legalBalls)
          : null;
      s.extras.total =
        s.extras.wides + s.extras.noBalls + s.extras.byes + s.extras.legByes;
      s.battingOrder = s.batting.map((b) => b.player);
      s.bowlingOrder = s.bowling.map((b) => b.player);
      for (const b of s.batting)
        b.strikeRate = b.balls ? (b.runs * 100) / b.balls : null;
      for (const b of s.bowling) {
        b.oversText = oversText(b.legalBalls, this.bpo);
        b.economy = b.legalBalls ? (b.runs * this.bpo) / b.legalBalls : null;
      }
      return s;
    });
    const out: MatchState = {
      innings,
      striker: null,
      nonStriker: null,
      bowler: null,
      prompt: null,
      result: this.result,
      yetToBat: [],
      eligibleBowlers: [],
      isFreeHit: false,
      lastManStanding: false,
    };
    const inn = this.live;
    if (this.result) out.prompt = "matchOver";
    else if (inn) {
      out.striker = inn.striker;
      out.nonStriker = inn.nonStriker;
      out.bowler = inn.bowler;
      out.prompt = inn.needsBatter
        ? "newBatter"
        : inn.needsBowler
          ? "newBowler"
          : null;
      out.yetToBat = inn.yet();
      out.isFreeHit = inn.freeHit;
      out.lastManStanding = inn.lastManStanding;
      out.eligibleBowlers = inn.field.filter(
        (p) =>
          p !== inn.bowler && !inn.previous.has(p) && !this.exceeds(p, inn),
      );
    } else {
      out.prompt = !this.innings.length && !this.toss ? "toss" : "openers";
      const batting =
        this.innings[0]?.state.bowlingTeam ??
        (this.toss
          ? this.toss.decision === "bat"
            ? this.toss.winner
            : this.other(this.toss.winner)
          : null);
      if (batting) {
        out.yetToBat = this.plan.squads[batting] ?? [];
        out.eligibleBowlers = this.plan.squads[this.other(batting)] ?? [];
      }
    }
    return out;
  }
}
