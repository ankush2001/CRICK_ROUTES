import { useState } from "react";
import { Pressable, View } from "react-native";
import type { Delivery } from "@crick-routes/core/src/analysis";
import { useTheme, withAlpha } from "../../design";
import { ContactMarker, contactKind } from "../../components/ContactMarker";
import { deliverySummary, lowConfidence, pitchMapSummary, pitchPosition } from "./analysisWords";

/**
 * Pitch map, behind the bowler with the batter's stumps at the top (as on TV). Marker shape and
 * colour are the contact result, fill is confidence, volt is the selected ball.
 *
 * For VoiceOver the whole map is one adjustable element (A11Y_AUDIT M8): swipe up or down to step
 * through the balls (each is read in words), double-tap to review the one you're on.
 */
export function PitchMap({
  deliveries,
  selected,
  select,
  open,
  dimmed,
}: {
  deliveries: Delivery[];
  selected?: string;
  select: (id: string) => void;
  /** Opens the review sheet for a ball. */
  open: (id: string) => void;
  /** Balls outside an evidence reel are drawn at 35 %. */
  dimmed?: (id: string) => boolean;
}) {
  const t = useTheme(),
    c = t.color;
  const [size, setSize] = useState({ width: 0, height: 300 });
  const points = deliveries.filter((d) => d.reviewState !== "REJECTED" && d.ball?.pitch);
  const at = Math.max(0, points.findIndex((d) => d.id === selected));
  const current = points.find((d) => d.id === selected);
  const step = (by: number) => {
    if (!points.length) return;
    const next = points[(at + by + points.length) % points.length]!;
    select(next.id);
  };
  return (
    <View
      accessible
      accessibilityRole="adjustable"
      accessibilityLabel="Pitch map"
      accessibilityHint={points.length ? "Swipe up or down to move between balls. Double-tap to review the ball." : undefined}
      accessibilityValue={{
        text: current
          ? deliverySummary(current)
          : pitchMapSummary(points.map((d) => ({ index: d.index, confidence: d.ball!.pitch!.confidence }))),
      }}
      accessibilityActions={[{ name: "increment" }, { name: "decrement" }, { name: "activate" }]}
      onAccessibilityAction={(e) => {
        if (e.nativeEvent.actionName === "increment") step(1);
        else if (e.nativeEvent.actionName === "decrement") step(-1);
        else if (e.nativeEvent.actionName === "activate" && current) open(current.id);
      }}
      onLayout={(e) => setSize(e.nativeEvent.layout)}
      style={{
        height: 300,
        backgroundColor: c.turf,
        borderRadius: t.radius.control,
        overflow: "hidden",
        alignItems: "center",
      }}
    >
      <View
        style={{
          position: "absolute",
          top: 8,
          bottom: 8,
          width: "34%",
          backgroundColor: c.pitch,
          borderRadius: 4,
        }}
      >
        {[0.08, 0.92].map((y) => (
          <View
            key={y}
            style={{
              position: "absolute",
              top: `${y * 100}%`,
              left: 0,
              right: 0,
              height: 2,
              backgroundColor: c.chalk,
              opacity: 0.8,
            }}
          />
        ))}
      </View>
      {size.width > 0 &&
        points.map((d) => {
          const p = d.ball!.pitch!,
            pos = pitchPosition(p.value),
            isSelected = d.id === selected,
            low = lowConfidence(p.confidence);
          return (
            <Pressable
              key={d.id}
              importantForAccessibility="no"
              accessibilityElementsHidden
              hitSlop={6}
              onPress={() => (isSelected ? open(d.id) : select(d.id))}
              style={{
                position: "absolute",
                left: pos.left * (size.width - 36),
                top: pos.top * (size.height - 36),
                width: 36,
                height: 36,
                alignItems: "center",
                justifyContent: "center",
                opacity: dimmed?.(d.id) ? 0.35 : 1,
              }}
            >
              {isSelected && (
                <View
                  style={{
                    position: "absolute",
                    width: 28,
                    height: 28,
                    borderRadius: 14,
                    borderWidth: 2,
                    borderColor: t.dark ? withAlpha(c.accent, 0.6) : c.textPrimary,
                  }}
                />
              )}
              <ContactMarker
                kind={contactKind(d.contact?.quality?.value)}
                low={low}
                size={isSelected ? 18 : 14}
                colour={isSelected ? c.accent : undefined}
              />
            </Pressable>
          );
        })}
    </View>
  );
}
