import { View } from "react-native";
import type { Delivery } from "@crick-routes/core/src/analysis";
import { Body } from "../../components/ui";
import { Icon } from "../../components/Icon";
import { useTheme } from "../../design";
import { movementGapFor } from "./analysisWords";

/**
 * Stands where a ball's body measurements would be when the engine said why there are none
 * (contract 1.4): an icon, the reason in words and one tip. Never colour alone; VoiceOver reads it
 * as one element. Renders nothing when there is no reason (older results stay as they were).
 */
export function MovementGapNote({ delivery }: { delivery: Delivery }) {
  const t = useTheme(),
    c = t.color;
  const gap = movementGapFor(delivery);
  if (!gap) return null;
  return (
    <View
      accessible
      accessibilityLabel={`Body movement not measured. ${gap.reason}. ${gap.tip}`}
      style={{
        flexDirection: "row",
        alignItems: "flex-start",
        gap: t.space.s,
        padding: t.space.s,
        borderRadius: t.radius.control,
        borderWidth: 1,
        borderColor: c.stroke,
        backgroundColor: c.surface,
      }}
    >
      <Icon name="camera" size={20} color={c.textSecondary} />
      <View style={{ flex: 1, gap: 2 }}>
        <Body size="caption">Body movement not measured</Body>
        <Body tone="primary" size="headline">{gap.reason}</Body>
        <Body size="callout">{gap.tip}</Body>
      </View>
    </View>
  );
}
