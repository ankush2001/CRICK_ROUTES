import type { PropsWithChildren } from "react";
import {
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  View,
} from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { colors as c } from "../design/tokens";
export function Screen({
  title,
  children,
}: PropsWithChildren<{ title: string }>) {
  return (
    <SafeAreaView edges={["top", "left", "right"]} style={styles.root}>
      <ScrollView
        contentContainerStyle={styles.content}
        keyboardShouldPersistTaps="handled"
      >
        <Text accessibilityRole="header" style={styles.heading}>
          {title}
        </Text>
        {children}
      </ScrollView>
    </SafeAreaView>
  );
}
export function Card({
  title,
  children,
}: PropsWithChildren<{ title?: string }>) {
  return (
    <View style={styles.card}>
      {title && (
        <Text accessibilityRole="header" style={styles.subheading}>
          {title}
        </Text>
      )}
      {children}
    </View>
  );
}
export function Body({ children }: PropsWithChildren) {
  return <Text style={styles.text}>{children}</Text>;
}
export function Button({
  title,
  onPress,
  disabled = false,
  selected = false,
}: {
  title: string;
  onPress: () => void;
  disabled?: boolean;
  selected?: boolean;
}) {
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityState={{ disabled, selected }}
      disabled={disabled}
      onPress={onPress}
      style={[styles.button, disabled && { opacity: 0.45 }]}
    >
      <Text style={styles.buttonText}>
        {selected ? "✓ " : ""}
        {title}
      </Text>
    </Pressable>
  );
}
export function Field({
  label,
  value,
  onChangeText,
  ...rest
}: {
  label: string;
  value: string;
  onChangeText: (value: string) => void;
  maxLength?: number;
  multiline?: boolean;
}) {
  return (
    <View style={{ gap: 6 }}>
      <Body>{label}</Body>
      <TextInput
        accessibilityLabel={label}
        value={value}
        onChangeText={onChangeText}
        style={styles.input}
        {...rest}
      />
    </View>
  );
}
export function Choices({
  label,
  values,
  selected,
  onSelect,
  disabled = false,
}: {
  label: string;
  values: readonly { id: string; name: string }[];
  selected?: string;
  onSelect: (id: string) => void;
  disabled?: boolean;
}) {
  return (
    <View style={{ gap: 8 }}>
      <Body>{label}</Body>
      <View style={styles.wrap}>
        {values.map((v) => (
          <Button
            key={v.id}
            title={v.name}
            selected={selected === v.id}
            onPress={() => onSelect(v.id)}
            disabled={disabled}
          />
        ))}
      </View>
    </View>
  );
}
export function ErrorText({ message }: { message: string }) {
  return message ? (
    <Text accessibilityRole="alert" style={styles.error}>
      {message}
    </Text>
  ) : null;
}
export const styles = StyleSheet.create({
  root: { flex: 1, backgroundColor: c.background },
  content: { padding: 20, gap: 16, paddingBottom: 40 },
  heading: { fontSize: 28, color: c.textPrimary, fontWeight: "700" },
  subheading: { fontSize: 21, color: c.textPrimary, fontWeight: "600" },
  text: { fontSize: 16, lineHeight: 24, color: c.textSecondary },
  card: { padding: 18, gap: 12, borderRadius: 20, backgroundColor: c.surface },
  button: {
    padding: 14,
    minHeight: 48,
    borderRadius: 12,
    backgroundColor: c.accent,
  },
  buttonText: { fontSize: 16, fontWeight: "600", color: c.onAccent },
  input: {
    padding: 14,
    minHeight: 48,
    fontSize: 17,
    color: c.textPrimary,
    backgroundColor: c.backgroundRaised,
    borderRadius: 12,
  },
  wrap: { flexDirection: "row", flexWrap: "wrap", gap: 8 },
  error: { fontSize: 16, lineHeight: 23, color: "#FFB547" },
});
