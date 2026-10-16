import { useEffect, useState } from "react";
import { Animated, View } from "react-native";
import Svg, { Circle, Line, Path, Rect } from "react-native-svg";
import { motion, useReducedMotion, useTheme, withAlpha } from "../design";

/**
 * The 22-yard strip, the app's one recurring shape (docs/UI_DIRECTION.md §2.5). A pitch with
 * chalk creases and stumps; the ball travels down it to show progress. Decorative versions are
 * hidden from screen readers; the progress version reads as a progress bar with words.
 */

/** Horizontal strip with one stop per step; the volt ball sits on the current step. */
export function StripProgress({
  steps,
  current,
  label,
}: {
  steps: number;
  /** Zero-based current step. */
  current: number;
  /** Spoken words for the current step ("Finding deliveries"). */
  label: string;
}) {
  const { color: c } = useTheme();
  const [width, setWidth] = useState(0);
  const h = 28,
    pad = 18,
    span = Math.max(1, steps - 1),
    x = (i: number) => pad + ((width - pad * 2) * i) / span,
    now = Math.max(0, Math.min(steps - 1, current));
  return (
    <View
      accessible
      accessibilityRole="progressbar"
      accessibilityLabel={label}
      accessibilityValue={{ min: 1, max: steps, now: now + 1, text: `Step ${now + 1} of ${steps}, ${label}` }}
      onLayout={(e) => setWidth(e.nativeEvent.layout.width)}
      style={{ height: h, width: "100%" }}
    >
      {width > 0 && (
        <Svg width={width} height={h}>
          <Rect x={0} y={4} width={width} height={h - 8} rx={4} fill={c.pitch} />
          <Line x1={10} y1={4} x2={10} y2={h - 4} stroke={c.marker} strokeWidth={1.5} />
          <Line x1={width - 10} y1={4} x2={width - 10} y2={h - 4} stroke={c.marker} strokeWidth={1.5} />
          <Line
            x1={x(0)}
            y1={h / 2}
            x2={x(now)}
            y2={h / 2}
            stroke={c.accent}
            strokeWidth={2}
            strokeDasharray="2 4"
            strokeLinecap="round"
          />
          {Array.from({ length: steps }, (_, i) =>
            i === now ? null : (
              <Circle key={i} cx={x(i)} cy={h / 2} r={2.5} fill={i < now ? c.marker : "none"} stroke={c.marker} strokeWidth={1.2} />
            ),
          )}
          <Circle cx={x(now)} cy={h / 2} r={8} fill={withAlpha(c.accent, 0.4)} />
          <Circle cx={x(now)} cy={h / 2} r={5.5} fill={c.accent} />
        </Svg>
      )}
    </View>
  );
}

/**
 * The hero strip for empty states: a freshly rolled pitch seen from the bowler's end, with the
 * dotted route of the ball fading in once (a static strip with Reduce Motion on).
 */
export function StripHero({ width = 120, height = 168 }: { width?: number; height?: number }) {
  const { color: c } = useTheme();
  const reduced = useReducedMotion();
  const [route] = useState(() => new Animated.Value(0));
  useEffect(() => {
    Animated.timing(route, {
      toValue: 1,
      duration: reduced ? motion.reduced : 600,
      useNativeDriver: true,
    }).start();
  }, [route, reduced]);
  const w = width,
    h = height,
    top = w * 0.35,
    bottom = w * 0.5,
    l = (y: number) => w / 2 - (top + ((bottom - top) * y) / h) / 2,
    r = (y: number) => w / 2 + (top + ((bottom - top) * y) / h) / 2;
  return (
    <View
      accessibilityElementsHidden
      importantForAccessibility="no-hide-descendants"
      style={{ width: w, height: h }}
    >
      <Svg width={w} height={h} style={{ position: "absolute" }}>
        <Rect x={0} y={0} width={w} height={h} rx={16} fill={c.turf} />
        {[0, 1, 2, 3].map((i) => (
          <Rect key={i} x={0} y={(h / 4) * i} width={w} height={h / 8} fill={c.turfStripe} />
        ))}
        <Path
          d={`M${l(10)} 10 L${r(10)} 10 L${r(h - 10)} ${h - 10} L${l(h - 10)} ${h - 10} Z`}
          fill={c.pitch}
        />
        <Line x1={l(28)} y1={28} x2={r(28)} y2={28} stroke={c.marker} strokeWidth={1.5} />
        <Line x1={l(h - 28)} y1={h - 28} x2={r(h - 28)} y2={h - 28} stroke={c.marker} strokeWidth={1.5} />
        {[-5, 0, 5].map((dx) => (
          <Circle key={dx} cx={w / 2 + dx} cy={18} r={1.6} fill={c.marker} />
        ))}
      </Svg>
      <Animated.View style={{ position: "absolute", opacity: route }}>
        <Svg width={w} height={h}>
          <Line
            x1={w / 2}
            y1={h - 20}
            x2={w / 2 + 4}
            y2={h * 0.42}
            stroke={c.accent}
            strokeWidth={2}
            strokeDasharray="2 5"
            strokeLinecap="round"
          />
          <Line
            x1={w / 2 + 4}
            y1={h * 0.42}
            x2={w / 2}
            y2={26}
            stroke={c.accent}
            strokeWidth={2}
            strokeDasharray="2 5"
            strokeLinecap="round"
          />
          <Circle cx={w / 2 + 4} cy={h * 0.42} r={7} fill={withAlpha(c.accent, 0.4)} />
          <Circle cx={w / 2 + 4} cy={h * 0.42} r={4.5} fill={c.accent} />
        </Svg>
      </Animated.View>
    </View>
  );
}
