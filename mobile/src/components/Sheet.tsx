import { useRef, type ReactNode } from "react";
import { KeyboardAvoidingView, Modal, Platform, ScrollView, Text, View } from "react-native";
import { useTheme } from "../design";
import { IconButton } from "./ui";
import { KeyboardReveal, useKeepFocusedFieldVisible } from "./keyboard";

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
  const scroll = useRef<ScrollView>(null);
  const reveal = useKeepFocusedFieldVisible(scroll);
  return (
    <Modal
      visible={visible}
      animationType="slide"
      presentationStyle="pageSheet"
      onRequestClose={onClose}
    >
      {/* The sheet shrinks above the keyboard so its fields and its Save stay visible. */}
      <KeyboardAvoidingView
        behavior={Platform.OS === "ios" ? "padding" : undefined}
        style={{ flex: 1, backgroundColor: t.color.backgroundRaised }}
      >
      <KeyboardReveal.Provider value={reveal}>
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
          ref={scroll}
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
      </KeyboardReveal.Provider>
      </KeyboardAvoidingView>
    </Modal>
  );
}
