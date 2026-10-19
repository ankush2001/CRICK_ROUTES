import { Pressable, Text, View } from "react-native";
import Svg, { Circle, Line, Rect } from "react-native-svg";
import { MicroLabel, wholeWords } from "../../components/ui";
import { Icon } from "../../components/Icon";
import { target, useLargeText, useTheme } from "../../design";
import type { PhoneSpot } from "./analysisSetupModel";

/**
 * "Where was the phone?" as three drawings, not words only (analysis rescue B). Each drawing is
 * the pitch from above with the batter at the top and a phone where it stood. The drawings are
 * decorative; the words carry the meaning for VoiceOver.
 */
export const phoneSpots: readonly { id: PhoneSpot; name: string; caption?: string }[] = [
  { id: "SIDE_ON", name: "Side-on", caption: "Best for batting" },
  { id: "BEHIND_BOWLER", name: "Behind the bowler" },
  { id: "BEHIND_BATTER", name: "Behind the batter" },
];

/** The pitch from above: batter's end at the top. `phone` is where the phone stood. */
export function SpotDrawing({
  spot,
  width = 72,
  height = 96,
  highlight,
}: {
  spot: PhoneSpot;
  width?: number;
  height?: number;
  /** Colour for the phone; the selected tile uses the accent. */
  highlight?: string;
}) {
  const { color: c } = useTheme();
  const phone = {
    SIDE_ON: { x: 60, y: 26 },
    BEHIND_BOWLER: { x: 36, y: 90 },
    BEHIND_BATTER: { x: 36, y: 6 },
  }[spot];
  return (
    <Svg width={width} height={height} viewBox="0 0 72 96" accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
      <Rect x={26} y={12} width={20} height={72} rx={2} fill={c.pitch} />
      {/* Creases and stumps at each end. */}
      <Line x1={22} y1={22} x2={50} y2={22} stroke={c.chalk} strokeWidth={1.5} />
      <Line x1={22} y1={74} x2={50} y2={74} stroke={c.chalk} strokeWidth={1.5} />
      <Line x1={32} y1={16} x2={40} y2={16} stroke={c.chalk} strokeWidth={3} />
      <Line x1={32} y1={80} x2={40} y2={80} stroke={c.chalk} strokeWidth={3} />
      {/* Batter at the top crease, bowler at the bottom. */}
      <Circle cx={36} cy={24} r={4} fill={c.textPrimary} />
      <Circle cx={36} cy={70} r={3} fill={c.textSecondary} />
      {/* The phone, a small rounded rectangle. */}
      <Rect
        x={phone.x - 5}
        y={phone.y - 6}
        width={10}
        height={12}
        rx={2.5}
        fill={highlight ?? c.textPrimary}
        stroke={c.background}
        strokeWidth={1}
      />
    </Svg>
  );
}

export function PhoneSpotPicker({
  label,
  value,
  onChange,
  disabled = false,
}: {
  label: string;
  value: PhoneSpot | null;
  onChange: (spot: PhoneSpot) => void;
  disabled?: boolean;
}) {
  const t = useTheme(),
    c = t.color,
    large = useLargeText();
  return (
    <View accessibilityRole="radiogroup" accessibilityLabel={label} style={{ gap: t.space.xs }}>
      <MicroLabel>{label}</MicroLabel>
      <View style={{ flexDirection: large ? "column" : "row", gap: t.space.xs }}>
        {phoneSpots.map((s) => {
          const on = value === s.id;
          return (
            <Pressable
              key={s.id}
              accessibilityRole="button"
              accessibilityLabel={s.caption ? `${s.name}, ${s.caption.toLowerCase()}` : s.name}
              accessibilityState={{ selected: on, disabled }}
              disabled={disabled}
              onPress={() => onChange(s.id)}
              style={({ pressed }) => ({
                flex: large ? undefined : 1,
                minHeight: target.min,
                flexDirection: large ? "row" : "column",
                alignItems: "center",
                gap: t.space.xs,
                padding: t.space.xs,
                borderRadius: t.radius.control,
                borderCurve: "continuous",
                backgroundColor: on ? c.surfaceHigh : c.surface,
                borderWidth: on ? 2 : 1,
                borderColor: on ? c.accent : c.strokeStrong,
                opacity: pressed && !disabled ? 0.75 : 1,
              })}
            >
              <SpotDrawing spot={s.id} highlight={on ? c.accent : undefined} width={large ? 48 : 72} height={large ? 64 : 96} />
              <View style={{ flex: large ? 1 : undefined, alignItems: large ? "flex-start" : "center", gap: 2 }}>
                <View style={{ flexDirection: "row", alignItems: "center", gap: 4 }}>
                  {on && <Icon name="check" size={16} color={c.accent} />}
                  <Text
                    {...wholeWords}
                    style={[t.type.callout, { color: c.textPrimary, fontWeight: on ? "700" : "600", textAlign: large ? "left" : "center", flexShrink: 1 }]}
                  >
                    {s.name}
                  </Text>
                </View>
                {!!s.caption && (
                  <Text {...wholeWords} style={[t.type.caption, { color: c.textSecondary, textAlign: large ? "left" : "center" }]}>
                    {s.caption}
                  </Text>
                )}
              </View>
            </Pressable>
          );
        })}
      </View>
    </View>
  );
}
