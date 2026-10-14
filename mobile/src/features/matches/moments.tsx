import { useEffect, useState, type ReactNode } from "react";
import { Animated, Easing, View } from "react-native";
import Svg, { Rect } from "react-native-svg";
import type { Ball } from "@crick-routes/core/src/scoring/types";
import { BallGlyph } from "../../components/BallGlyph";
import { motion, useTheme } from "../../design";

/**
 * Signature moments on the scoring screen (docs/UI_DIRECTION.md section 3), with the built-in
 * Animated API. Each one is decoration over the real score: pointer events pass through, so the
 * next ball can always be tapped mid-animation, and with Reduce Motion each becomes a short fade.
 */

const AnimatedRect = Animated.createAnimatedComponent(Rect);

/**
 * Moment 1, "over the rope": a chalk arc sweeps once round the score header's border; on a six a
 * small ball arcs over the top. Reduced motion: no arc (the FOUR/SIX word carries it).
 */
export function RopeSweep({
  width,
  height,
  six,
  reduced,
}: {
  width: number;
  height: number;
  six: boolean;
  reduced: boolean;
}) {
  const t = useTheme(),
    c = t.color;
  const r = t.radius.card,
    perimeter = 2 * (width + height) - (8 - 2 * Math.PI) * r;
  const [sweep] = useState(() => new Animated.Value(perimeter)),
    [fade] = useState(() => new Animated.Value(1)),
    [arc] = useState(() => new Animated.Value(0));
  useEffect(() => {
    if (reduced || width <= 0) return;
    Animated.sequence([
      // Stroke-dash animation runs on the JS driver (one short path, UI_DIRECTION 3).
      Animated.timing(sweep, { toValue: 0, duration: motion.rope, easing: Easing.out(Easing.cubic), useNativeDriver: false }),
      Animated.timing(fade, { toValue: 0, duration: 200, useNativeDriver: false }),
    ]).start();
    if (six)
      Animated.timing(arc, { toValue: 1, duration: 520, easing: Easing.inOut(Easing.quad), useNativeDriver: true }).start();
  }, [reduced, width, six, sweep, fade, arc]);
  if (reduced || width <= 0) return null;
  return (
    <View testID="moment.rope" pointerEvents="none" style={{ position: "absolute", left: 0, top: 0, width, height }}>
      <Svg width={width} height={height}>
        <AnimatedRect
          x={1.5}
          y={1.5}
          width={width - 3}
          height={height - 3}
          rx={r}
          fill="none"
          stroke={c.boundary}
          strokeWidth={3}
          strokeDasharray={`${perimeter} ${perimeter}`}
          strokeDashoffset={sweep}
          opacity={fade}
        />
      </Svg>
      {six && (
        <Animated.View
          style={{
            position: "absolute",
            left: 0,
            top: 6,
            opacity: arc.interpolate({ inputRange: [0, 0.1, 0.9, 1], outputRange: [0, 1, 1, 0] }),
            transform: [
              { translateX: arc.interpolate({ inputRange: [0, 1], outputRange: [12, width - 28] }) },
              {
                translateY: arc.interpolate({
                  inputRange: [0, 0.25, 0.5, 0.75, 1],
                  outputRange: [14, -2, -8, -2, 14],
                }),
              },
            ],
          }}
        >
          <View style={{ width: 14, height: 14, borderRadius: 7, backgroundColor: c.boundary, borderWidth: 2, borderColor: c.surface }} />
        </Animated.View>
      )}
    </View>
  );
}

/**
 * Moment 2, "stumps rattled": three stumps; the two bails pop up and tilt. Shown beside the
 * WICKET word. Reduced motion: the stumps appear with the bails already off, no movement.
 */
export function Bails({ reduced }: { reduced: boolean }) {
  const t = useTheme(),
    c = t.color;
  const [pop] = useState(() => new Animated.Value(reduced ? 1 : 0)),
    [tilt] = useState(() => new Animated.Value(reduced ? 1 : 0));
  useEffect(() => {
    if (reduced) return;
    Animated.parallel([
      Animated.sequence([
        Animated.timing(pop, { toValue: 1, duration: 110, easing: Easing.out(Easing.quad), useNativeDriver: true }),
        Animated.spring(pop, { toValue: 0, stiffness: 260, damping: 14, useNativeDriver: true }),
      ]),
      Animated.spring(tilt, { toValue: 1, stiffness: 260, damping: 14, useNativeDriver: true }),
    ]).start();
  }, [pop, tilt, reduced]);
  const bail = (dir: 1 | -1) => (
    <Animated.View
      style={{
        position: "absolute",
        top: 0,
        left: dir < 0 ? 0 : 9,
        width: 9,
        height: 3,
        borderRadius: 1.5,
        backgroundColor: c.wicket,
        transform: [
          { translateY: pop.interpolate({ inputRange: [0, 1], outputRange: [0, -6] }) },
          { rotate: tilt.interpolate({ inputRange: [0, 1], outputRange: ["0deg", `${dir * 18}deg`] }) },
        ],
      }}
    />
  );
  return (
    <View testID="moment.bails" accessibilityElementsHidden importantForAccessibility="no-hide-descendants" pointerEvents="none" style={{ width: 18, height: 26 }}>
      {[0, 7.5, 15].map((x) => (
        <View key={x} style={{ position: "absolute", left: x, top: 4, width: 3, height: 22, borderRadius: 1.5, backgroundColor: c.textPrimary }} />
      ))}
      {bail(-1)}
      {bail(1)}
    </View>
  );
}

/**
 * Moment 3, "into the book": the finished over's glyphs slide left, shrink and fade (staggered),
 * as its chip appears in Recent overs. Reduced motion: a 150 ms fade.
 */
export function OverIntoBook({ balls, reduced, onDone }: { balls: Ball[]; reduced: boolean; onDone: () => void }) {
  const [values] = useState(() => balls.map(() => new Animated.Value(0)));
  useEffect(() => {
    Animated.stagger(
      reduced ? 0 : 30,
      values.map((v) =>
        Animated.timing(v, {
          toValue: 1,
          duration: reduced ? motion.reduced : 320,
          easing: Easing.inOut(Easing.quad),
          useNativeDriver: true,
        }),
      ),
    ).start(() => onDone());
  }, [values, reduced, onDone]);
  return (
    <View
      testID="moment.overIntoBook"
      pointerEvents="none"
      accessibilityElementsHidden
      importantForAccessibility="no-hide-descendants"
      style={{ position: "absolute", left: 0, right: 0, top: 0, bottom: 0, flexDirection: "row", alignItems: "center", gap: 6 }}
    >
      {balls.map((b, i) => (
        <Animated.View
          key={i}
          style={{
            opacity: values[i].interpolate({ inputRange: [0, 1], outputRange: [1, 0] }),
            transform: reduced
              ? []
              : [
                  { translateX: values[i].interpolate({ inputRange: [0, 1], outputRange: [0, -60 - i * 12] }) },
                  { scale: values[i].interpolate({ inputRange: [0, 1], outputRange: [1, 0.6] }) },
                ],
          }}
        >
          <BallGlyph ball={b} size={26} />
        </Animated.View>
      ))}
    </View>
  );
}

/** A new over chip in Recent overs: springs in from 0.8 (a fade with Reduce Motion). */
export function SpringIn({ animate, reduced, children }: { animate: boolean; reduced: boolean; children: ReactNode }) {
  const [v] = useState(() => new Animated.Value(animate ? 0 : 1));
  useEffect(() => {
    if (!animate) return;
    if (reduced) Animated.timing(v, { toValue: 1, duration: motion.reduced, useNativeDriver: true }).start();
    else Animated.spring(v, { toValue: 1, stiffness: 220, damping: 18, useNativeDriver: true }).start();
  }, [animate, reduced, v]);
  return (
    <Animated.View
      style={{
        opacity: reduced ? v : v.interpolate({ inputRange: [0, 1], outputRange: [0.4, 1] }),
        transform: reduced ? [] : [{ scale: v.interpolate({ inputRange: [0, 1], outputRange: [0.8, 1] }) }],
      }}
    >
      {children}
    </Animated.View>
  );
}
