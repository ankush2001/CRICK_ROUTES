import type { Ball } from "@crick-routes/core/src/scoring/types";

/**
 * One delivery in the scorer's notation (docs/UI_DIRECTION.md §2.6). Shape carries the meaning
 * and colour only reinforces it, so it reads in greyscale and for colour-blind scorers.
 *
 * Dot •, runs as numerals, four in a rounded square, six in a circle, W on a red disc,
 * wide +, no-ball runs in a circle, bye runs in Δ, leg bye runs in ∇, wall runs in [ ].
 */
export type GlyphKind =
  | "dot"
  | "runs"
  | "four"
  | "six"
  | "wicket"
  | "wide"
  | "noBall"
  | "bye"
  | "legBye"
  | "wall"
  | "empty";

export interface GlyphInfo {
  kind: GlyphKind;
  /** Text inside the glyph ("" for a dot). */
  text: string;
  /** VoiceOver words. */
  label: string;
}

const dismissalWords: Record<string, string> = {
  bowled: "bowled",
  caught: "caught",
  lbw: "LBW",
  runOut: "run out",
  stumped: "stumped",
  hitWicket: "hit wicket",
  retiredOut: "retired out",
  obstructingField: "obstructing the field",
};

const plural = (n: number, one: string, many = `${one}s`) =>
  `${n} ${n === 1 ? one : many}`;

/** Describes a ball for the glyph and for screen readers. Pure, so it is unit-tested. */
export function describeBall(ball: Ball, edited = false): GlyphInfo {
  const bat = ball.batRuns ?? 0,
    extraRuns = ball.extraRuns ?? 0,
    suffix = edited ? ", edited" : "";
  let info: GlyphInfo;
  if (ball.wicket) {
    const how = dismissalWords[ball.wicket.kind] ?? ball.wicket.kind;
    info = { kind: "wicket", text: "W", label: `Wicket, ${how}` };
  } else if (ball.extra === "wide") {
    // Runs beyond the wide's own penalty (the penalty depends on the match rules).
    const more = extraRuns + bat;
    info = {
      kind: "wide",
      text: more ? `${more}` : "",
      label: more ? `Wide plus ${plural(more, "run")}` : "Wide",
    };
  } else if (ball.extra === "noBall") {
    const more = extraRuns + bat;
    info = {
      kind: "noBall",
      text: more ? `${more}` : "",
      label: more ? `No-ball plus ${plural(more, "run")}` : "No-ball",
    };
  } else if (ball.extra === "bye") {
    const n = extraRuns || bat || 1;
    info = { kind: "bye", text: `${n}`, label: plural(n, "bye") };
  } else if (ball.extra === "legBye") {
    const n = extraRuns || bat || 1;
    info = { kind: "legBye", text: `${n}`, label: plural(n, "leg bye") };
  } else if (ball.wall) {
    const where =
      ball.wall === "sideWall" ? "Side wall" : ball.wall === "backWall" ? "Back wall" : "Roof";
    info = { kind: "wall", text: `${bat}`, label: `${where}, ${bat}` };
  } else if (bat === 6 && ball.isBoundary !== false) {
    info = { kind: "six", text: "6", label: "Six" };
  } else if (bat === 4 && ball.isBoundary) {
    info = { kind: "four", text: "4", label: "Four" };
  } else if (bat === 0) {
    info = { kind: "dot", text: "", label: "Dot ball" };
  } else {
    info = { kind: "runs", text: `${bat}`, label: plural(bat, "run") };
  }
  return { ...info, label: info.label + suffix };
}

