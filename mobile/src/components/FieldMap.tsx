import { useState } from "react";
import { Pressable, Text, View, type GestureResponderEvent, type LayoutChangeEvent } from "react-native";
import Svg, { ClipPath, Circle, Defs, Ellipse, G, Line, Path, Rect, Text as SvgText } from "react-native-svg";
import { shotRegion, shotRegions, viewAngle, type ShotDistance, type ShotPlacement } from "@crick-routes/core/src/scoring/shots";
import { useFontScale, useTheme, withAlpha } from "../design";
import { fieldGeometry, lineKind, lineWidth, placementWords, type FieldGeometry, type LineKind, type Point } from "./fieldGeometry";
import type { WheelShot } from "./wagonWheelText";

/** Width that tests (no layout pass) and the first frame draw at. */
const defaultWidth = 300;

/** Measures its own width so the field fills the card, keeping the field's aspect ratio. */
export function useFieldWidth(max = 380) {
  const [width, setWidth] = useState(defaultWidth);
  return {
    width: Math.min(width, max),
    onLayout: (e: LayoutChangeEvent) => {
      const w = Math.round(e.nativeEvent.layout.width);
      if (w > 0 && w !== width) setWidth(w);
    },
  };
}

/**
 * The top-down ground (UI_DIRECTION 2.7, "Wagon wheel"): turf with mown stripes, a dashed
 * 30-yard ring, the rope, the strip in the middle and region labels at the rim, mirrored for a
 * left-hander. Draws shot lines and a marker on top. Purely visual: callers add the gesture and
 * the accessibility.
 */
export function FieldCanvas({
  width,
  hand,
  shots = [],
  selected = null,
  marker = null,
  highlight = null,
  labels = true,
}: {
  width: number;
  hand?: string | null;
  shots?: readonly WheelShot[];
  /** Index into `shots` of the line being looked at: volt; the rest dim to 35%. */
  selected?: number | null;
  /** The ball being placed. */
  marker?: Pick<ShotPlacement, "angleDeg" | "distance"> | null;
  /** A region id to tint (the one the marker is in). */
  highlight?: string | null;
  labels?: boolean;
}) {
  const t = useTheme(),
    c = t.color,
    fontScale = useFontScale();
  // Region labels grow with the text size; past 1.6x they'd overlap the rim, so they step
  // aside and the named region list (the accessible path) carries them (4a-scoring note).
  const labelSize = Math.round(11 * Math.min(Math.max(fontScale, 1), 1.6)),
    showLabels = labels && fontScale <= 1.6;
  const g = fieldGeometry(width),
    { centre, a, b } = g;
  const rope = t.dark ? c.chalk : c.strokeStrong;
  const stripes = Math.ceil(g.height / 18);
  const region = highlight ? shotRegions.find((r) => r.id === highlight) : undefined;
  const wedge = region
    ? [g.origin, ...Array.from({ length: 25 }, (_, i) => g.point(viewAngle(region.lower + ((region.upper - region.lower) * i) / 24, hand), 1))]
    : [];
  const order = shots.map((_, i) => i).filter((i) => i !== selected);
  if (selected !== null && shots[selected]) order.push(selected);
  const ink = (kind: LineKind) =>
    kind === "four" || kind === "six" ? c.boundary : kind === "wicket" ? c.wicket : kind === "dot" ? c.textSecondary : c.textPrimary;
  return (
    <Svg width={g.width} height={g.height} accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
      <Defs>
        <ClipPath id="field">
          <Ellipse cx={centre.x} cy={centre.y} rx={a} ry={b} />
        </ClipPath>
      </Defs>
      <Ellipse cx={centre.x} cy={centre.y} rx={a} ry={b} fill={c.turf} />
      <G clipPath="url(#field)">
        {Array.from({ length: stripes }, (_, i) =>
          i % 2 ? <Rect key={i} x={0} y={i * 18} width={g.width} height={18} fill={c.turfStripe} /> : null,
        )}
      </G>
      {wedge.length > 0 && (
        <Path d={`M${wedge.map((p) => `${p.x} ${p.y}`).join("L")}Z`} fill={withAlpha(c.accent, 0.16)} />
      )}
      {shotRegions.map((r) => {
        const from = g.point(viewAngle(r.lower, hand), 0.18),
          to = g.point(viewAngle(r.lower, hand), 1);
        return <Line key={r.id} x1={from.x} y1={from.y} x2={to.x} y2={to.y} stroke={withAlpha(c.textPrimary, 0.1)} strokeWidth={1} />;
      })}
      <Ellipse cx={centre.x} cy={centre.y} rx={a * 0.5} ry={b * 0.5} fill="none" stroke={withAlpha(rope, 0.7)} strokeWidth={1} strokeDasharray="4 4" />
      <Ellipse cx={centre.x} cy={centre.y} rx={a} ry={b} fill="none" stroke={rope} strokeWidth={2} />
      <Pitch g={g} />
      {showLabels &&
        shotRegions.map((r) => {
          const p = g.point(viewAngle(r.centreAngle, hand), 0.8);
          const on = r.id === highlight;
          return (
            <SvgText
              key={r.id}
              x={p.x}
              y={p.y + labelSize / 3}
              fontSize={labelSize}
              fontWeight={on ? "800" : "600"}
              fill={on ? c.textPrimary : c.textSecondary}
              textAnchor="middle"
            >
              {r.title}
            </SvgText>
          );
        })}
      {/* The selected line is drawn last, so later lines never hide it. */}
      {order.map((i) => {
        const s = shots[i],
          kind = lineKind(s.runs, s.isBoundary, !!s.wicket),
          end = g.end(s.shot, hand, kind === "six"),
          on = selected === i,
          colour = on ? c.accent : ink(kind);
        return (
          <G key={`${s.eventIndex}-${i}`} opacity={selected === null || on ? 1 : 0.35}>
            <Line x1={g.origin.x} y1={g.origin.y} x2={end.x} y2={end.y} stroke={colour} strokeWidth={lineWidth[kind] + (on ? 1.5 : 0)} strokeLinecap="round" />
            <LineEnd kind={kind} at={end} colour={colour} />
          </G>
        );
      })}
      {!!marker && <Marker g={g} marker={marker} hand={hand} />}
      <Circle cx={g.origin.x} cy={g.origin.y} r={4} fill={c.textPrimary} />
    </Svg>
  );
}

function Pitch({ g }: { g: FieldGeometry }) {
  const { color: c } = useTheme();
  const x = g.centre.x - g.pitchWidth / 2,
    y = g.centre.y - g.pitchLength / 2;
  return (
    <>
      <Rect x={x} y={y} width={g.pitchWidth} height={g.pitchLength} rx={2} fill={c.pitch} />
      {[y + 4, y + g.pitchLength - 4].map((cy) => (
        <Line key={cy} x1={x - 3} y1={cy} x2={x + g.pitchWidth + 3} y2={cy} stroke={c.chalk} strokeWidth={1} />
      ))}
    </>
  );
}

/** A four ends in a square cap, a six in a ring past the rope, a wicket in a cross, runs in a dot. */
function LineEnd({ kind, at, colour }: { kind: LineKind; at: Point; colour: string }) {
  switch (kind) {
    case "four":
      return <Rect x={at.x - 3.5} y={at.y - 3.5} width={7} height={7} fill={colour} />;
    case "six":
      return <Circle cx={at.x} cy={at.y} r={5} fill="none" stroke={colour} strokeWidth={2} />;
    case "wicket":
      return <Path d={`M${at.x - 4} ${at.y - 4}L${at.x + 4} ${at.y + 4}M${at.x + 4} ${at.y - 4}L${at.x - 4} ${at.y + 4}`} stroke={colour} strokeWidth={2} strokeLinecap="round" />;
    case "dot":
      return <Circle cx={at.x} cy={at.y} r={2} fill={colour} />;
    default:
      return <Circle cx={at.x} cy={at.y} r={2.5} fill={colour} />;
  }
}

function Marker({ g, marker, hand }: { g: FieldGeometry; marker: Pick<ShotPlacement, "angleDeg" | "distance">; hand?: string | null }) {
  const t = useTheme(),
    c = t.color;
  const end = g.end({ ...marker, type: null }, hand);
  return (
    <>
      <Line x1={g.origin.x} y1={g.origin.y} x2={end.x} y2={end.y} stroke={c.accent} strokeWidth={3} strokeLinecap="round" />
      {/* On the light ground volt is only 3.8:1, so the marker gets an ink outline (UI_DIRECTION 2.1). */}
      <Circle cx={end.x} cy={end.y} r={9} fill={c.accent} stroke={t.dark ? c.onAccent : c.textPrimary} strokeWidth={2} />
    </>
  );
}

/**
 * The field you tap: one tap is a batter-frame angle and a distance (inner ring, outfield or
 * boundary from how far out the tap is). VoiceOver users get a region list instead (the caller
 * decides); this element still says what's placed.
 */
export function FieldMap({
  hand,
  marker = null,
  onPlace,
  disabled = false,
  testID = "fieldMap",
  maxWidth,
}: {
  hand?: string | null;
  marker?: Pick<ShotPlacement, "angleDeg" | "distance"> | null;
  onPlace: (placement: { angleDeg: number; distance: ShotDistance }) => void;
  disabled?: boolean;
  testID?: string;
  maxWidth?: number;
}) {
  const { width, onLayout } = useFieldWidth(maxWidth);
  const g = fieldGeometry(width);
  return (
    <View onLayout={onLayout} style={{ alignItems: "center", alignSelf: "stretch" }}>
      <Pressable
        testID={testID}
        accessibilityLabel="Field map"
        accessibilityValue={{ text: marker ? placementWords(marker) : "Nothing placed" }}
        accessibilityHint="Use the region list to place the ball with VoiceOver"
        disabled={disabled}
        onPress={(e: GestureResponderEvent) => {
          const { locationX: x, locationY: y } = e.nativeEvent;
          onPlace(g.placementAt({ x, y }, hand));
        }}
        style={{ width: g.width, height: g.height }}
      >
        <FieldCanvas width={g.width} hand={hand} marker={marker} highlight={marker ? shotRegion(marker.angleDeg).id : null} />
      </Pressable>
    </View>
  );
}

/** "Leg side ◂ ▸ Off side" under a field (behind the batter), mirrored for a left-hander. */
export function FieldSides({ hand }: { hand?: string | null }) {
  const t = useTheme(),
    c = t.color;
  const left = hand === "LEFT";
  return (
    <View
      accessible
      accessibilityLabel={
        left ? "Left-handed batter: the field is mirrored, off side on the left" : "Leg side on the left, off side on the right"
      }
      style={{ flexDirection: "row", alignItems: "center", justifyContent: "space-between", gap: t.space.xs }}
    >
      <Text style={[t.type.micro, { color: c.textTertiary }]}>{left ? "Off side" : "Leg side"}</Text>
      {left && <Text style={[t.type.caption, { color: c.textSecondary }]}>Left-hander: mirrored</Text>}
      <Text style={[t.type.micro, { color: c.textTertiary }]}>{left ? "Leg side" : "Off side"}</Text>
    </View>
  );
}
