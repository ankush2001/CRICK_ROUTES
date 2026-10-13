import type { ReactNode } from "react";
import { Modal, ScrollView, Text, View } from "react-native";
import { useTheme } from "../design";
import { IconButton } from "./ui";

/**
 * A page sheet over the current screen (review a ball, a drill, a guide). It is a real modal,
 * so VoiceOver focus moves into it and stays there until it closes (A11Y_AUDIT M7).
 */
export function Sheet({
  visible,
  title,
  onClose,
  children,
  footer,
}: {
  visible: boolean;
  title: string;
  onClose: () => void;
  children: ReactNode;
  /** Pinned under the scrolling content, in thumb reach (the sheet's actions). */
  footer?: ReactNode;
}) {
  const t = useTheme();
  return (
    <Modal
      visible={visible}
      animationType="slide"
      presentationStyle="pageSheet"
      onRequestClose={onClose}
    >
      <View style={{ flex: 1, backgroundColor: t.color.backgroundRaised }}>
        <View
          style={{ flexDirection: "row", alignItems: "center", padding: t.space.m, gap: t.space.s }}
        >
          <Text
            accessibilityRole="header"
            style={[t.type.title2, { color: t.color.textPrimary, flex: 1 }]}
          >
            {title}
          </Text>
          <IconButton icon="close" label="Close" onPress={onClose} />
        </View>
        <ScrollView
          contentContainerStyle={{
            padding: t.space.m,
            paddingTop: 0,
            gap: t.space.m,
            paddingBottom: t.space.xl,
          }}
          keyboardShouldPersistTaps="handled"
        >
          {children}
        </ScrollView>
        {!!footer && (
          <View
            style={{
              padding: t.space.m,
              gap: t.space.xs,
              borderTopWidth: 1,
              borderTopColor: t.color.stroke,
            }}
          >
            {footer}
          </View>
        )}
      </View>
    </Modal>
  );
}
