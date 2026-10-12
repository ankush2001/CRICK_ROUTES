export type Dismissal =
  | "bowled"
  | "caught"
  | "lbw"
  | "runOut"
  | "stumped"
  | "hitWicket"
  | "retiredOut"
  | "obstructingField";
export interface Wicket {
  kind: Dismissal;
  batter: string;
  fielder?: string | null;
}
export interface Ball {
  batRuns?: number;
  extra?: "wide" | "noBall" | "bye" | "legBye" | null;
  extraRuns?: number;
  isBoundary?: boolean;
  wicket?: Wicket | null;
  wall?: "sideWall" | "backWall" | "roof" | null;
  shot?: unknown;
}
export interface HouseRules {
  lastManStanding?: boolean;
  rebowlNoBalls?: boolean;
  freeHit?: boolean;
  retireAt?: number | null;
  retiredCanReturn?: boolean;
  sideWall?: WallRule | null;
  backWall?: WallRule | null;
  roof?: WallRule | null;
}
export interface WallRule {
  runs?: number;
  out?: boolean;
}
export interface MatchConfig {
  id: string;
  teamA: string;
  teamB: string;
  oversPerInnings: number;
  ballsPerOver?: number;
  playersPerSide: number;
  maxOversPerBowler?: number | null;
  wideRuns?: number;
  noBallRuns?: number;
  date: string;
  venue?: string | null;
  ownerAccountID?: string;
  scorerAccountIDs?: string[];
  format?: "standard" | "box" | "gully" | "custom";
  houseRules?: HouseRules | null;
}
export interface ScoringTeam {
  id: string;
  name: string;
  shortName: string;
  colorHex: string;
  playerIDs: string[];
}
export interface ScoringPlayer {
  id: string;
  name: string;
  role?: string;
  battingHand?: string;
  bowlingStyle?: string;
}
export type Correction = {
  type: "correction";
  at: string;
  by?: string | null;
  byName?: string | null;
} & (
  | {
      edit: "ball";
      target: number;
      ball: Ball;
      striker?: string | null;
      bowler?: string | null;
      newBatter?: string | null;
    }
  | { edit: "overBowler"; innings: number; overs: number[]; bowler: string }
  | { edit: "swapPlayers"; player: string; with: string }
);
export type MatchEvent =
  | ({ type: "ball" } & Ball)
  | { type: "toss"; winner: string; decision: "bat" | "bowl" }
  | {
      type: "startInnings";
      batting: string;
      striker: string;
      nonStriker: string;
      bowler: string;
    }
  | { type: "newBatter" | "newBowler" | "retiredHurt"; player: string }
  | { type: "swapStrike" | "endInnings" }
  | Correction;
export interface Match {
  config: MatchConfig;
  teams: ScoringTeam[];
  players: ScoringPlayer[];
  events: MatchEvent[];
}
export interface BatterLine {
  player: string;
  runs: number;
  balls: number;
  fours: number;
  sixes: number;
  out: boolean;
  dismissal: Dismissal | null;
  fielder: string | null;
  dismissedBy: string | null;
  retiredHurt: boolean;
  retiredAtCap: boolean;
  strikeRate: number | null;
}
export interface BowlerLine {
  player: string;
  legalBalls: number;
  maidens: number;
  runs: number;
  wickets: number;
  wides: number;
  noBalls: number;
  oversText: string;
  economy: number | null;
}
export interface Over {
  number: number;
  bowler: string;
  runs: number;
  wickets: number;
  balls: Ball[];
  isComplete: boolean;
  legalBalls: number;
}
export interface Innings {
  battingTeam: string;
  bowlingTeam: string;
  runs: number;
  wickets: number;
  legalBalls: number;
  extras: {
    wides: number;
    noBalls: number;
    byes: number;
    legByes: number;
    total: number;
  };
  batting: BatterLine[];
  bowling: BowlerLine[];
  fallOfWickets: {
    wicketNumber: number;
    runs: number;
    ballsIntoInnings: number;
    batter: string;
  }[];
  overs: Over[];
  target: number | null;
  isComplete: boolean;
  oversText: string;
  runRate: number | null;
  requiredRunRate: number | null;
  runsNeeded: number | null;
  battingOrder: string[];
  bowlingOrder: string[];
}
export interface MatchState {
  innings: Innings[];
  striker: string | null;
  nonStriker: string | null;
  bowler: string | null;
  prompt: "toss" | "openers" | "newBatter" | "newBowler" | "matchOver" | null;
  result: string | null;
  yetToBat: string[];
  eligibleBowlers: string[];
  isFreeHit: boolean;
  lastManStanding: boolean;
}
export interface Delivery {
  eventIndex: number;
  innings: number;
  over: number;
  label: string;
  ball: Ball;
  striker: string;
  nonStriker: string | null;
  bowler: string | null;
  isEdited: boolean;
}
export class ScoringError extends Error {
  constructor(public code: string) {
    super(code);
    this.name = "ScoringError";
  }
}
export function reject(code: string): never {
  throw new ScoringError(code);
}
export const normalBall = (
  b: Ball,
): Required<Pick<Ball, "batRuns" | "extraRuns" | "isBoundary">> & Ball => ({
  batRuns: 0,
  extraRuns: 0,
  isBoundary: false,
  extra: null,
  wicket: null,
  ...b,
});
export const retirement = (b: Ball) => b.wicket?.kind === "retiredOut";
export const runsRun = (b: Ball) =>
  (b.isBoundary || b.wall ? 0 : (b.batRuns ?? 0)) + (b.extraRuns ?? 0);
export const clone = <T>(value: T): T => JSON.parse(JSON.stringify(value));
