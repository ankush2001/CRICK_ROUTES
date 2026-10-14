import Svg, { Circle, Path, Rect } from "react-native-svg";
import { useTheme, type Palette } from "../design";

/**
 * A delivery's contact result as shape and colour (design/tokens.json `encoding`): middled is a
 * filled circle, an edge a diamond, beaten a cross, pads a square, no contact a ring. Fill is
 * confidence: low-confidence balls are hollow with a dashed outline at full opacity, so they keep
 * 3:1 contrast on the pitch (Maya B2). Colour is never the only channel.
 */
export type ContactKind = "middled" | "edge" | "beaten" | "pads" | "noContact" | "unknown";

export function contactKind(quality?: string | null): ContactKind {
  switch (quality) {
    case "MIDDLED":
      return "middled";
    case "THICK_EDGE":
    case "THIN_EDGE":
      return "edge";
    case "BEATEN":
      return "beaten";
    case "PADS":
      return "pads";
    case "NO_CONTACT":
      return "noContact";
    default:
      return "unknown";
  }
}

export const contactWords: Record<ContactKind, string> = {
  middled: "Middled",
  edge: "Edge",
  beaten: "Beaten",
  pads: "Pads",
  noContact: "No contact",
  unknown: "Contact not measured",
};

export function contactColour(kind: ContactKind, c: Palette): string {
  return {
    middled: c.boundary,
    edge: c.warning,
    beaten: c.wicket,
    pads: c.pads,
    noContact: c.noContact,
    unknown: c.marker,
  }[kind];
}

export function ContactMarker({
  kind,
  low = false,
  size = 14,
  colour,
}: {
  kind: ContactKind;
  /** Low confidence: hollow and dashed. */
  low?: boolean;
  size?: number;
  /** Override (the selected ball is volt). */
  colour?: string;
}) {
  const { color: c } = useTheme();
  const tint = colour ?? contactColour(kind, c),
    fill = low ? "none" : tint,
    stroke = { stroke: tint, strokeWidth: 2.2, ...(low ? { strokeDasharray: "3 2" } : {}) };
  const shape = (() => {
    switch (kind) {
      case "middled":
        return <Circle cx={12} cy={12} r={8} fill={fill} {...stroke} />;
      case "edge":
        return <Path d="M12 3 L21 12 L12 21 L3 12 Z" fill={fill} {...stroke} />;
      case "beaten":
        return <Path d="M5 5 L19 19 M19 5 L5 19" {...stroke} strokeWidth={3.2} strokeLinecap="round" />;
      case "pads":
        return <Rect x={4} y={4} width={16} height={16} rx={2} fill={fill} {...stroke} />;
      case "noContact":
        return <Circle cx={12} cy={12} r={7.5} fill="none" {...stroke} strokeWidth={2.6} />;
      default:
        return <Circle cx={12} cy={12} r={6} fill="none" {...stroke} strokeDasharray="2 2" />;
    }
  })();
  return (
    <Svg width={size} height={size} viewBox="0 0 24 24">
      {shape}
    </Svg>
  );
}
