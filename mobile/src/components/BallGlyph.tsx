import { View } from "react-native";
import Svg, { Circle, Path, Rect, Text as SvgText } from "react-native-svg";
import type { Ball } from "@crick-routes/core/src/scoring/types";
import { useTheme, withAlpha } from "../design";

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

export function BallGlyph({
  ball,
  size = 28,
  edited = false,
  latest = false,
}: {
  /** `null` draws an empty chalk slot (a ball still to come in this over). */
  ball: Ball | null;
  size?: number;
  edited?: boolean;
  /** The ball just bowled: a volt ring (the ball you're looking at). */
  latest?: boolean;
}) {
  const { color: c } = useTheme();
  const info: GlyphInfo = ball
    ? describeBall(ball, edited)
    : { kind: "empty", text: "", label: "Ball to come" };
  const fontSize = info.text.length > 1 ? 10 : 12;
  const warn = c.warning;
  const shape = (() => {
    switch (info.kind) {
      case "empty":
        return (
          <Circle cx={12} cy={12} r={9} stroke={c.strokeStrong} strokeWidth={1.5} strokeDasharray="2 2.5" fill="none" />
        );
      case "dot":
        return <Circle cx={12} cy={12} r={3.2} fill={c.textSecondary} />;
      case "four":
        return <Rect x={3} y={3} width={18} height={18} rx={5} stroke={c.boundary} strokeWidth={2} fill={withAlpha(c.boundary, 0.12)} />;
      case "six":
        return <Circle cx={12} cy={12} r={9.5} stroke={c.boundary} strokeWidth={2.5} fill={withAlpha(c.boundary, 0.22)} />;
      case "wicket":
        return <Circle cx={12} cy={12} r={10.5} fill={c.wicket} />;
      case "wide":
        return info.text ? null : <Path d="M12 6v12M6 12h12" stroke={warn} strokeWidth={2.5} strokeLinecap="round" />;
      case "noBall":
        return <Circle cx={12} cy={12} r={9} stroke={warn} strokeWidth={1.8} fill="none" />;
      case "bye":
        return <Path d="M12 2.8L21.5 20H2.5z" stroke={warn} strokeWidth={1.8} strokeLinejoin="round" fill="none" />;
      case "legBye":
        return <Path d="M12 21.2L21.5 4H2.5z" stroke={warn} strokeWidth={1.8} strokeLinejoin="round" fill="none" />;
      case "wall":
        return <Path d="M7 3.5H4.5v17H7M17 3.5h2.5v17H17" stroke={c.textPrimary} strokeWidth={1.8} strokeLinecap="round" fill="none" />;
      default:
        return null;
    }
  })();
  const textColor =
    info.kind === "wicket"
      ? c.onWicket
      : info.kind === "four" || info.kind === "six"
        ? c.boundary
        : ["wide", "noBall", "bye", "legBye"].includes(info.kind)
          ? warn
          : c.textPrimary;
  const textY =
    info.kind === "bye" ? 16.5 : info.kind === "legBye" ? 12.5 : 16.2;
  const text =
    info.kind === "wide" && info.text ? `+${info.text}` : info.text;
  return (
    <View
      accessible
      accessibilityLabel={info.label}
      style={{
        width: size + (latest ? 6 : 0),
        height: size + (latest ? 6 : 0),
        alignItems: "center",
        justifyContent: "center",
        borderRadius: 999,
        borderWidth: latest ? 2 : 0,
        borderColor: latest ? c.accent : "transparent",
      }}
    >
      <Svg width={size} height={size} viewBox="0 0 24 24">
        {shape}
        {!!text && (
          <SvgText
            x={12}
            y={textY}
            fontSize={info.kind === "bye" || info.kind === "legBye" ? fontSize - 2 : fontSize + (info.kind === "runs" ? 3 : 0)}
            fontWeight="700"
            fill={textColor}
            textAnchor="middle"
          >
            {text}
          </SvgText>
        )}
        {edited && <Path d="M17 1h6v6z" fill={warn} />}
      </Svg>
    </View>
  );
}
