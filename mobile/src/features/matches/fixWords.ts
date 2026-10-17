import { normalBall, type Ball } from "@crick-routes/core/src/scoring/match";
import { dismissalWords, extraWords } from "./words";

/** One ball as the fix form sees it: the ball, who faced it and who bowled it. */
export interface BallFacts {
  ball: Ball;
  striker: string;
  bowler: string | null;
  newBatter?: string | null;
  /** The bowler change covers the whole over. */
  wholeOver?: boolean;
}

const runsWords = (b: Ball) => {
  const n = normalBall(b),
    r = n.batRuns ?? 0;
  if (n.isBoundary && r === 4) return "a four";
  if (n.isBoundary && r === 6) return "a six";
  return `${r} ${r === 1 ? "run" : "runs"}`;
};
const extraWord = (b: Ball) => {
  const n = normalBall(b);
  if (!n.extra) return "no extra";
  const runs = n.extraRuns ? ` + ${n.extraRuns}` : "";
  return `${extraWords[n.extra].toLowerCase()}${runs}`;
};
const wicketWord = (b: Ball, name: (id: string | null) => string) => {
  const w = normalBall(b).wicket;
  if (!w) return "not out";
  const by = w.fielder ? ` (${name(w.fielder)})` : "";
  return `${dismissalWords[w.kind] ?? w.kind}, ${name(w.batter)}${by}`;
};

/**
 * What a fix changes, in plain words: ["2 → 3 runs", "wicket added: Bowled, Ravi"]. Empty when
 * nothing changed, so "Nothing changed" is only ever said when it's true.
 */
export function fixChanges(before: BallFacts, after: BallFacts, name: (id: string | null) => string): string[] {
  const out: string[] = [];
  const [b, a] = [before.ball, after.ball];
  if (runsWords(b) !== runsWords(a)) {
    const plain = (x: Ball) => !normalBall(x).isBoundary;
    out.push(
      plain(b) && plain(a)
        ? `${normalBall(b).batRuns ?? 0} → ${runsWords(a)}`
        : `${runsWords(b)} → ${runsWords(a)}`,
    );
  }
  if (extraWord(b) !== extraWord(a)) out.push(`${extraWord(b)} → ${extraWord(a)}`);
  const [wb, wa] = [wicketWord(b, name), wicketWord(a, name)];
  if (wb !== wa)
    out.push(
      !normalBall(b).wicket
        ? `wicket added: ${wa}`
        : !normalBall(a).wicket
          ? `wicket removed (${wb})`
          : `${wb} → ${wa}`,
    );
  if (before.striker !== after.striker) out.push(`facing: ${name(before.striker)} → ${name(after.striker)}`);
  if (before.bowler !== after.bowler)
    out.push(`bowler: ${name(before.bowler)} → ${name(after.bowler)}${after.wholeOver ? " (whole over)" : ""}`);
  if (after.newBatter && after.newBatter !== before.newBatter) out.push(`next batter: ${name(after.newBatter)}`);
  return out;
}

/** "Ball 0.6 fixed: 2 → 3 runs" (the success line after Save). */
export function fixSummary(label: string, changes: readonly string[]): string {
  return `Ball ${label} fixed: ${changes.join("; ")}`;
}
