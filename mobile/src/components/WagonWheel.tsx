import { useState } from "react";
import { Pressable, Text, View, type GestureResponderEvent } from "react-native";
import Svg, { Circle, Line, Rect } from "react-native-svg";
import { useLargeText, useTheme, withAlpha } from "../design";
import { FieldCanvas, FieldSides, useFieldWidth } from "./FieldMap";
import { fieldGeometry, lineKind, nearestLine } from "./fieldGeometry";
import { shotWords, wheelSummary, zonesFor, type WheelShot } from "./wagonWheelText";
import { MicroLabel, wholeWords } from "./ui";

/**
 * A wagon wheel: a line from the striker to where each placed ball went, a run-total legend by
 * region, and a tap on a line to see the ball. For VoiceOver it is one adjustable element: the
 * value is a spoken summary, and swiping up or down steps through the balls.
 */
export function WagonWheel({
  title,
  shots,
  hand,
  describe,
  onOpenBall,
  maxWidth = 360,
}: {
  /** Who or what the wheel is for, spoken first: "Kohli", "Innings 1". */
  title: string;
  shots: readonly WheelShot[];
  /** Draw mirrored for a left-hander; null draws as a right-hander sees the field. */
  hand?: string | null;
  /** Extra words for the selected ball ("Kohli off Bumrah"). */
  describe?: (shot: WheelShot) => string;
  /** Shown as "Open this ball" under a selected line. */
  onOpenBall?: (eventIndex: number) => void;
  maxWidth?: number;
}) {
  const t = useTheme(),
    c = t.color;
  const { width, onLayout } = useFieldWidth(maxWidth);
  const [selected, setSelected] = useState<number | null>(null);
  const g = fieldGeometry(width);
  const chosen = selected !== null ? shots[selected] : undefined;
  const words = (s: WheelShot) => `${shotWords(s)}${describe ? `. ${describe(s)}` : ""}`;
  const step = (by: number) => {
    if (!shots.length) return;
    setSelected((i) => (i === null ? (by > 0 ? 0 : shots.length - 1) : (i + by + shots.length) % shots.length));
  };
  if (!shots.length)
    return (
      <Text {...wholeWords} style={[t.type.callout, { color: c.textSecondary }]}>
        No placed shots yet. After a run or a boundary, tap where the ball went.
      </Text>
    );
  return (
    <View style={{ gap: t.space.s }}>
      <View onLayout={onLayout} style={{ alignItems: "center", alignSelf: "stretch" }}>
        <Pressable
          testID="wagonWheel"
          accessibilityRole="adjustable"
          accessibilityLabel={`Wagon wheel, ${title}`}
          accessibilityValue={{ text: chosen ? words(chosen) : wheelSummary(title, shots) }}
          accessibilityHint="Swipe up or down to step through the balls"
          accessibilityActions={[{ name: "increment" }, { name: "decrement" }]}
          onAccessibilityAction={(e) => step(e.nativeEvent.actionName === "increment" ? 1 : -1)}
          onPress={(e: GestureResponderEvent) => {
            const { locationX: x, locationY: y } = e.nativeEvent;
            const ends = shots.map((s) => g.end(s.shot, hand, lineKind(s.runs, s.isBoundary) === "six"));
            const hit = nearestLine({ x, y }, g.origin, ends);
            setSelected(hit === selected ? null : hit);
          }}
          style={{ width: g.width, height: g.height }}
        >
          <FieldCanvas width={g.width} hand={hand} shots={shots} selected={selected} />
        </Pressable>
      </View>
      <FieldSides hand={hand} />
      {chosen ? (
        <View
          style={{
            gap: t.space.xs,
            padding: t.space.s,
            borderRadius: t.radius.control,
            backgroundColor: c.surfaceHigh,
            borderWidth: 2,
            borderColor: c.accent,
          }}
        >
          <Text {...wholeWords} accessibilityLiveRegion="polite" style={[t.type.callout, { color: c.textPrimary, fontWeight: "600" }]}>
            {words(chosen)}
          </Text>
          <View style={{ flexDirection: "row", gap: t.space.m, flexWrap: "wrap" }}>
            {!!onOpenBall && (
              <Pressable
                accessibilityRole="button"
                onPress={() => onOpenBall(chosen.eventIndex)}
                style={{ minHeight: 44, justifyContent: "center" }}
              >
                <Text {...wholeWords} style={[t.type.callout, { color: c.accent, fontWeight: "700" }]}>Open this ball</Text>
              </Pressable>
            )}
            <Pressable accessibilityRole="button" onPress={() => setSelected(null)} style={{ minHeight: 44, justifyContent: "center" }}>
              <Text {...wholeWords} style={[t.type.callout, { color: c.textSecondary, fontWeight: "600" }]}>Show all</Text>
            </Pressable>
          </View>
        </View>
      ) : (
        <Text {...wholeWords} style={[t.type.caption, { color: c.textTertiary }]}>Tap a line to see the ball.</Text>
      )}
      <Legend />
      <ZoneList shots={shots} />
    </View>
  );
}

/** Line shapes, so the wheel never relies on colour alone. Hidden from VoiceOver (the value says it). */
function Legend() {
  const t = useTheme(),
    c = t.color;
  const key = (label: string, end: "runs" | "four" | "six") => (
    <View key={label} style={{ flexDirection: "row", alignItems: "center", gap: 4 }}>
      <Svg width={26} height={12}>
        <Line x1={1} y1={6} x2={18} y2={6} stroke={end === "runs" ? c.textPrimary : c.boundary} strokeWidth={end === "six" ? 3 : end === "four" ? 2 : 1.5} />
        {end === "runs" && <Circle cx={19} cy={6} r={2.5} fill={c.textPrimary} />}
        {end === "four" && <Rect x={16} y={2.5} width={7} height={7} fill={c.boundary} />}
        {end === "six" && <Circle cx={20} cy={6} r={4.5} fill="none" stroke={c.boundary} strokeWidth={2} />}
      </Svg>
      <Text {...wholeWords} style={[t.type.caption, { color: c.textSecondary }]}>{label}</Text>
    </View>
  );
  return (
    <View
      accessibilityElementsHidden
      importantForAccessibility="no-hide-descendants"
      style={{ flexDirection: "row", flexWrap: "wrap", gap: t.space.m }}
    >
      {key("1–3 runs", "runs")}
      {key("Four", "four")}
      {key("Six", "six")}
    </View>
  );
}

/** Runs by region, biggest first: the wheel as a list (large text and VoiceOver read this). */
export function ZoneList({ shots }: { shots: readonly WheelShot[] }) {
  const t = useTheme(),
    c = t.color;
  const large = useLargeText();
  const zones = zonesFor(shots),
    top = Math.max(1, zones.ranked[0]?.runs ?? 1);
  if (!zones.ranked.length) return null;
  const off = zones.offSideShare === null ? null : Math.round(zones.offSideShare * 100);
  return (
    <View style={{ gap: 6 }}>
      <View style={{ flexDirection: "row", justifyContent: "space-between", flexWrap: "wrap", gap: t.space.xs }}>
        <MicroLabel>Runs by region</MicroLabel>
        {off !== null && (
          <Text {...wholeWords} style={[t.type.caption, { color: c.textSecondary }]}>{`Off ${off}% · Leg ${100 - off}%`}</Text>
        )}
      </View>
      {zones.ranked.map((z) => {
        const share = zones.totalRuns ? Math.round((z.runs / zones.totalRuns) * 100) : 0;
        const boundaries = [
          z.fours ? `${z.fours} ${z.fours === 1 ? "four" : "fours"}` : "",
          z.sixes ? `${z.sixes} ${z.sixes === 1 ? "six" : "sixes"}` : "",
        ].filter(Boolean);
        return (
          <View
            key={z.region.id}
            accessible
            accessibilityLabel={`${z.region.title}: ${z.runs} ${z.runs === 1 ? "run" : "runs"} from ${z.shots} ${z.shots === 1 ? "shot" : "shots"}, ${share} percent${boundaries.length ? `, ${boundaries.join(", ")}` : ""}`}
            testID={`zone.${z.region.id}`}
            // At large text the region name gets its own full-width line, so "Mid-wicket" is
            // never squeezed into a column and broken mid-word (panel rerun, Ravi).
            style={
              large
                ? { gap: 2, minHeight: 28 }
                : { flexDirection: "row", alignItems: "center", gap: t.space.xs, minHeight: 28, flexWrap: "wrap" }
            }
          >
            <Text {...wholeWords} style={[t.type.callout, { color: c.textPrimary }, !large && { minWidth: 92 }]}>
              {z.region.title}
            </Text>
            <View style={large ? { flexDirection: "row", alignItems: "center", gap: t.space.xs } : { flex: 1, flexDirection: "row", alignItems: "center", gap: t.space.xs, minWidth: 140 }}>
              <View style={{ flex: 1, minWidth: 40, height: 6, borderRadius: 3, backgroundColor: withAlpha(c.textSecondary, 0.15) }}>
                <View style={{ width: `${Math.max(4, (z.runs / top) * 100)}%`, height: 6, borderRadius: 3, backgroundColor: c.textSecondary }} />
              </View>
              <Text {...wholeWords} style={[t.type.number, { fontSize: 15, color: c.textPrimary, minWidth: 28, textAlign: "right" }]}>{z.runs}</Text>
              <Text {...wholeWords} style={[t.type.caption, { color: c.textSecondary, minWidth: 36, textAlign: "right" }]}>{`${share}%`}</Text>
            </View>
          </View>
        );
      })}
    </View>
  );
}
