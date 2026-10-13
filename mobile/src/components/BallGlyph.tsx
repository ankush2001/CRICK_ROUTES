import { View } from "react-native";
import Svg, { Circle, Path, Rect, Text as SvgText } from "react-native-svg";
import type { Ball } from "@crick-routes/core/src/scoring/types";
import { useTheme, withAlpha } from "../design";
import { describeBall, type GlyphInfo } from "./ballNotation";

export { describeBall };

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
