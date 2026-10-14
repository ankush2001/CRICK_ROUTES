import { View } from "react-native";
import Svg, { Circle, Ellipse, Line, Path, Rect } from "react-native-svg";
import { useTheme, withAlpha } from "../design";
import { StripHero } from "./Strip";

/**
 * Empty-state art, one drawing per kind of screen so they don't all look alike
 * (usability note, 2026-10-13). Drawn from the ground tokens; decorative and hidden from
 * screen readers, because the empty state's words carry the meaning.
 */
export type EmptyArtKind =
  | "strip"
  | "stumps"
  | "camera"
  | "scorebook"
  | "teams"
  | "gauge"
  | "cloud"
  | "share";

export function EmptyArt({ kind = "strip", size = 120 }: { kind?: EmptyArtKind; size?: number }) {
  const { color: c } = useTheme();
  if (kind === "strip") return <StripHero width={size * 0.8} height={size * 1.1} />;
  const line = { stroke: c.marker, strokeWidth: 3, strokeLinecap: "round" as const, fill: "none" };
  const art = (() => {
    switch (kind) {
      case "stumps":
        // Three stumps and two bails on the crease: a match waiting to start.
        return (
          <>
            <Line x1={30} y1={92} x2={90} y2={92} {...line} />
            {[46, 60, 74].map((x) => (
              <Line key={x} x1={x} y1={40} x2={x} y2={90} {...line} strokeWidth={5} />
            ))}
            <Line x1={44} y1={36} x2={59} y2={36} {...line} />
            <Line x1={61} y1={36} x2={76} y2={36} {...line} />
            <Circle cx={92} cy={74} r={7} fill={c.accent} />
          </>
        );
      case "camera":
        // A phone on a tripod facing the nets.
        return (
          <>
            <Path d="M24 30 L24 92 M24 30 Q60 18 96 30 L96 92" {...line} strokeWidth={2} opacity={0.6} />
            <Path d="M30 44 H90 M30 60 H90 M30 76 H90" {...line} strokeWidth={1} opacity={0.35} />
            <Rect x={48} y={54} width={24} height={16} rx={3} fill={c.surface} stroke={c.marker} strokeWidth={2.5} />
            <Circle cx={60} cy={62} r={4} fill={c.accent} />
            <Path d="M60 70 L50 100 M60 70 L70 100 M60 70 L60 100" {...line} strokeWidth={2.5} />
          </>
        );
      case "scorebook":
        return (
          <>
            <Rect x={30} y={24} width={60} height={74} rx={6} fill={c.surface} stroke={c.marker} strokeWidth={2.5} />
            <Line x1={40} y1={24} x2={40} y2={98} {...line} strokeWidth={2} />
            {[40, 52, 64, 76].map((y) => (
              <Line key={y} x1={48} y1={y} x2={82} y2={y} stroke={c.textTertiary} strokeWidth={2} />
            ))}
            <Circle cx={54} cy={40} r={2.5} fill={c.marker} />
            <Rect x={62} y={46} width={10} height={10} rx={2} stroke={c.boundary} strokeWidth={2} fill="none" />
          </>
        );
      case "teams":
        // Two caps.
        return (
          <>
            <Path d="M22 70 Q22 44 46 44 Q70 44 70 70 Z" fill={withAlpha(c.marker, 0.2)} stroke={c.marker} strokeWidth={2.5} />
            <Path d="M66 70 H86" {...line} />
            <Path d="M50 82 Q50 56 74 56 Q98 56 98 82 Z" fill={withAlpha(c.marker, 0.12)} stroke={c.marker} strokeWidth={2.5} />
            <Path d="M94 82 H108" {...line} />
          </>
        );
      case "gauge":
        return (
          <>
            <Path d="M24 86 A36 36 0 1 1 96 86" {...line} />
            {[0, 1, 2, 3, 4].map((i) => {
              const a = Math.PI * (1 + i / 4);
              return (
                <Line
                  key={i}
                  x1={60 + 30 * Math.cos(a)}
                  y1={86 + 30 * Math.sin(a)}
                  x2={60 + 36 * Math.cos(a)}
                  y2={86 + 36 * Math.sin(a)}
                  {...line}
                  strokeWidth={2}
                />
              );
            })}
            <Line x1={60} y1={86} x2={78} y2={62} stroke={c.accent} strokeWidth={4} strokeLinecap="round" />
            <Circle cx={60} cy={86} r={5} fill={c.marker} />
          </>
        );
      case "cloud":
        return (
          <>
            <Path d="M36 82 A16 16 0 0 1 40 50 A22 22 0 0 1 82 46 A18 18 0 0 1 86 82 Z" fill={withAlpha(c.marker, 0.15)} stroke={c.marker} strokeWidth={2.5} />
            <Path d="M60 92 V62 M50 72 L60 62 L70 72" {...line} />
          </>
        );
      case "share":
        return (
          <>
            <Rect x={34} y={30} width={52} height={52} rx={6} fill={c.surface} stroke={c.marker} strokeWidth={2.5} />
            {[0, 1, 2].map((i) =>
              [0, 1, 2].map((j) =>
                (i + j) % 2 === 0 ? (
                  <Rect key={`${i}${j}`} x={42 + i * 13} y={38 + j * 13} width={10} height={10} fill={c.marker} />
                ) : null,
              ),
            )}
            <Ellipse cx={60} cy={98} rx={28} ry={4} fill={withAlpha(c.marker, 0.2)} />
          </>
        );
    }
  })();
  return (
    <View
      accessibilityElementsHidden
      importantForAccessibility="no-hide-descendants"
      style={{ width: size, height: size, borderRadius: 20, overflow: "hidden", backgroundColor: c.turf }}
    >
      <Svg width={size} height={size} viewBox="0 0 120 120">
        {[0, 1, 2, 3].map((i) => (
          <Rect key={i} x={0} y={i * 30} width={120} height={15} fill={c.turfStripe} />
        ))}
        {art}
      </Svg>
    </View>
  );
}
