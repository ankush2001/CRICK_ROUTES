import Svg, { Circle, Path, Rect } from "react-native-svg";

/**
 * Our own cricket icon set (docs/UI_DIRECTION.md §2.6): 24 pt grid, 2 pt stroke, round caps.
 * Drawn in SVG so iOS and Android look the same and nothing needs a licence. Icons are
 * decorative: the control that holds one carries the spoken label.
 */
export type IconName =
  | "home"
  | "analysis"
  | "matches"
  | "teams"
  | "me"
  | "chevronRight"
  | "chevronLeft"
  | "undo"
  | "plus"
  | "share"
  | "play"
  | "ball"
  | "more"
  | "close"
  | "check"
  | "sun"
  | "speed"
  | "list"
  | "camera"
  | "shield"
  | "stumps"
  | "swap"
  | "flag"
  | "reload"
  | "settings";

export function Icon({
  name,
  size = 24,
  color,
  filled = false,
}: {
  name: IconName;
  size?: number;
  color: string;
  /** Active tab: the main shape takes a soft fill. */
  filled?: boolean;
}) {
  const stroke = {
    stroke: color,
    strokeWidth: 2,
    strokeLinecap: "round" as const,
    strokeLinejoin: "round" as const,
    fill: "none",
  };
  const soft = filled ? { fill: color, fillOpacity: 0.22 } : {};
  return (
    <Svg
      width={size}
      height={size}
      viewBox="0 0 24 24"
      accessibilityElementsHidden
      importantForAccessibility="no-hide-descendants"
    >
      {glyph(name, color, stroke, soft)}
    </Svg>
  );
}

type Stroke = {
  stroke: string;
  strokeWidth: number;
  strokeLinecap: "round";
  strokeLinejoin: "round";
  fill: string;
};

function glyph(
  name: IconName,
  color: string,
  s: Stroke,
  soft: { fill?: string; fillOpacity?: number },
) {
  switch (name) {
    case "home":
      // The 22 yards from above: creases, stumps and the ball on the strip.
      return (
        <>
          <Rect x={7.5} y={2.5} width={9} height={19} rx={1.5} {...s} {...soft} />
          <Path d="M7.5 6.5H16.5M7.5 17.5H16.5" {...s} />
          <Circle cx={12} cy={12} r={1.8} fill={color} />
        </>
      );
    case "analysis":
      // A camera with the ball in its lens.
      return (
        <>
          <Path d="M8.5 6.5L10 4h4l1.5 2.5" {...s} />
          <Rect x={2.5} y={6.5} width={19} height={13} rx={3} {...s} {...soft} />
          <Circle cx={12} cy={13} r={4} {...s} />
          <Circle cx={12} cy={13} r={1.5} fill={color} />
        </>
      );
    case "matches":
      // A scorebook.
      return (
        <>
          <Rect x={5} y={3} width={14} height={18} rx={2} {...s} {...soft} />
          <Path d="M8.5 3v18M11.5 8H16M11.5 11.5H16M11.5 15H14" {...s} />
        </>
      );
    case "teams":
      return (
        <>
          <Circle cx={9} cy={8.5} r={3} {...s} {...soft} />
          <Path d="M3.5 19.5c0-3.3 2.5-5.5 5.5-5.5s5.5 2.2 5.5 5.5" {...s} />
          <Circle cx={16.5} cy={9} r={2.5} {...s} />
          <Path d="M16 14c2.6 0 4.5 2 4.5 5.5" {...s} />
        </>
      );
    case "me":
      // A batting helmet with its grille.
      return (
        <>
          <Path d="M5 14a7 7 0 0 1 14 0v1H5z" {...s} {...soft} />
          <Path d="M7 15v3.5h10V15M12 15v3.5M3.5 15h3" {...s} />
        </>
      );
    case "chevronRight":
      return <Path d="M9 5.5l6.5 6.5L9 18.5" {...s} />;
    case "chevronLeft":
      return <Path d="M15 5.5L8.5 12l6.5 6.5" {...s} />;
    case "undo":
      return <Path d="M9.5 5.5L5 10l4.5 4.5M5 10h9.5a5 5 0 0 1 0 10H11" {...s} />;
    case "plus":
      return <Path d="M12 5v14M5 12h14" {...s} />;
    case "share":
      return <Path d="M12 3.5v11M8 7.5l4-4 4 4M6 11v8.5h12V11" {...s} />;
    case "play":
      return <Path d="M8 5.5v13l10-6.5z" {...s} fill={color} />;
    case "ball":
      return (
        <>
          <Circle cx={12} cy={12} r={8} {...s} {...soft} />
          <Path d="M8 6.5c2.2 3 2.2 8 0 11M16 6.5c-2.2 3-2.2 8 0 11" {...s} />
        </>
      );
    case "more":
      return (
        <>
          <Circle cx={6} cy={12} r={1.6} fill={color} />
          <Circle cx={12} cy={12} r={1.6} fill={color} />
          <Circle cx={18} cy={12} r={1.6} fill={color} />
        </>
      );
    case "close":
      return <Path d="M6 6l12 12M18 6L6 18" {...s} />;
    case "check":
      return <Path d="M5 12.5l4.5 4.5L19 7" {...s} />;
    case "sun":
      return (
        <>
          <Circle cx={12} cy={12} r={4} {...s} />
          <Path
            d="M12 2.5v2M12 19.5v2M2.5 12h2M19.5 12h2M5.3 5.3l1.4 1.4M17.3 17.3l1.4 1.4M5.3 18.7l1.4-1.4M17.3 6.7l1.4-1.4"
            {...s}
          />
        </>
      );
    case "speed":
      return <Path d="M4 17a8 8 0 1 1 16 0M12 17l4-5" {...s} />;
    case "list":
      return (
        <>
          <Path d="M9 7h11M9 12h11M9 17h11" {...s} />
          <Circle cx={4.5} cy={7} r={1.2} fill={color} />
          <Circle cx={4.5} cy={12} r={1.2} fill={color} />
          <Circle cx={4.5} cy={17} r={1.2} fill={color} />
        </>
      );
    case "camera":
      return (
        <>
          <Path d="M8.5 6.5L10 4h4l1.5 2.5" {...s} />
          <Rect x={2.5} y={6.5} width={19} height={13} rx={3} {...s} {...soft} />
          <Circle cx={12} cy={13} r={4} {...s} />
        </>
      );
    case "shield":
      return (
        <Path
          d="M12 3l7 3v5.5c0 4.5-3 7.8-7 9.5-4-1.7-7-5-7-9.5V6z"
          {...s}
          {...soft}
        />
      );
    case "stumps":
      return <Path d="M8 6v14M12 6v14M16 6v14M7 4h4.2M12.8 4H17" {...s} />;
    case "swap":
      return <Path d="M5 8h13l-3-3M19 16H6l3 3" {...s} />;
    case "flag":
      return <Path d="M6 21V4h11l-2 4 2 4H6" {...s} />;
    case "settings":
      return (
        <>
          <Circle cx={12} cy={12} r={3} {...s} />
          <Path
            d="M12 2.8v3M12 18.2v3M2.8 12h3M18.2 12h3M5.5 5.5l2.1 2.1M16.4 16.4l2.1 2.1M5.5 18.5l2.1-2.1M16.4 7.6l2.1-2.1"
            {...s}
          />
          <Circle cx={12} cy={12} r={6.5} {...s} {...soft} />
        </>
      );
    case "reload":
      return <Path d="M19 12a7 7 0 1 1-2-4.9M19 4v4h-4" {...s} />;
  }
}
