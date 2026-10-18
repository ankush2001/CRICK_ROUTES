import { View } from "react-native";
import Svg, { Circle, Line, Rect, Text as SvgText } from "react-native-svg";
import { Body, MicroLabel } from "../../components/ui";
import { useLargeText, useTheme } from "../../design";

/**
 * Honest camera advice before analysing (analysis rescue C). From behind the bowler the bowler's
 * body hides the batter at release and the batter is small in the picture, so we say what this
 * spot can and can't measure, with a drawing of the better spot.
 */
export const behindBowlerAdvice =
  "From here we can measure length and speed. For footwork and head position, film side-on from about 10–15 m at waist height.";

export function CameraAdvice() {
  const t = useTheme(),
    c = t.color,
    large = useLargeText();
  return (
    <View
      accessible
      accessibilityLabel={`What this camera spot can measure. ${behindBowlerAdvice}`}
      style={{
        flexDirection: large ? "column" : "row",
        gap: t.space.s,
        padding: t.space.s,
        borderRadius: t.radius.control,
        backgroundColor: c.surfaceHigh,
        borderWidth: 1,
        borderColor: c.stroke,
      }}
    >
      <BetterSpotDrawing />
      <View style={{ flex: large ? undefined : 1, gap: 4 }}>
        <MicroLabel>What this spot can measure</MicroLabel>
        <Body tone="primary" size="callout">
          {behindBowlerAdvice}
        </Body>
      </View>
    </View>
  );
}

/** The pitch from above: today's spot (behind the bowler) and the better one (side-on, 10–15 m). */
function BetterSpotDrawing() {
  const { color: c } = useTheme();
  return (
    <Svg width={96} height={96} viewBox="0 0 96 96" accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
      <Rect x={22} y={10} width={18} height={72} rx={2} fill={c.pitch} />
      <Line x1={18} y1={20} x2={44} y2={20} stroke={c.chalk} strokeWidth={1.5} />
      <Line x1={18} y1={72} x2={44} y2={72} stroke={c.chalk} strokeWidth={1.5} />
      <Circle cx={31} cy={22} r={4} fill={c.textPrimary} />
      {/* Today: behind the bowler. */}
      <Rect x={26} y={84} width={10} height={10} rx={2} fill={c.textSecondary} />
      {/* Better: side-on, level with the batter, about 10–15 m away. */}
      <Line x1={44} y1={22} x2={74} y2={22} stroke={c.accent} strokeWidth={1.5} strokeDasharray="3 3" />
      <Rect x={74} y={16} width={12} height={12} rx={2.5} fill={c.accent} />
      <SvgText x={60} y={40} fontSize={10} fill={c.textSecondary} textAnchor="middle">
        10–15 m
      </SvgText>
    </Svg>
  );
}
