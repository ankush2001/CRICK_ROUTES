import { Text, View } from "react-native";
import { useTheme, withAlpha } from "../design";
import { confidenceText, type ConfidenceLevel } from "./confidence";

/**
 * "No measured number without a badge" (DESIGN.md). Bars and the word carry the level, so
 * colour is never alone; low is tinted warning; not measurable is dashed.
 */
export function ConfidenceBadge({
  level,
  sampleSize,
  simulated = false,
}: {
  level: ConfidenceLevel;
  sampleSize?: number;
  simulated?: boolean;
}) {
  const t = useTheme(),
    c = t.color;
  const text = confidenceText(level, sampleSize, simulated),
    tint = level === "low" ? c.warning : c.textSecondary,
    none = level === "notMeasurable";
  return (
    <View
      accessible
      accessibilityLabel={text.spoken}
      testID={`confidenceBadge.${level}`}
      style={{
        alignSelf: "flex-start",
        flexDirection: "row",
        alignItems: "center",
        gap: 6,
        paddingHorizontal: 8,
        paddingVertical: 4,
        borderRadius: t.radius.chip,
        backgroundColor: none ? "transparent" : withAlpha(tint, 0.12),
        borderWidth: none ? 1 : 0,
        borderStyle: "dashed",
        borderColor: c.strokeStrong,
      }}
    >
      {!none && (
        <View style={{ flexDirection: "row", alignItems: "flex-end", gap: 2, height: 12 }}>
          {[0, 1, 2].map((i) => (
            <View
              key={i}
              style={{
                width: 3,
                height: 6 + i * 3,
                borderRadius: 2,
                backgroundColor: tint,
                opacity: i < text.bars ? 1 : 0.25,
              }}
            />
          ))}
        </View>
      )}
      <Text style={[t.type.caption, { color: tint }]}>{text.shown}</Text>
    </View>
  );
}
