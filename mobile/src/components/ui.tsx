import {
  useEffect,
  useRef,
  useState as useStateSafe,
  type PropsWithChildren,
  type ReactNode,
} from "react";
import {
  AccessibilityInfo,
  ActivityIndicator,
  Pressable,
  ScrollView,
  Switch,
  Text,
  TextInput,
  View,
  type KeyboardTypeOptions,
  type StyleProp,
  type TextInputProps,
  type TextStyle,
  type ViewStyle,
} from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { accessibilityTextAt, target, useFontScale, useLargeText, useTheme, withAlpha } from "../design";
import { Icon, type IconName } from "./Icon";
import { EmptyArt, type EmptyArtKind } from "./EmptyArt";
import { announce, focusOn } from "./a11y";
import { KeyboardReveal, useKeepFocusedFieldVisible, useRevealOnFocus } from "./keyboard";

/** Text props that wrap at word boundaries, never inside a word (panel #4: "Matc/hes"). */
export const wholeWords = {
  textBreakStrategy: "simple",
  lineBreakStrategyIOS: "standard",
  android_hyphenationFrequency: "none",
} as const;

/**
 * Shared building blocks for every screen (docs/UI_DIRECTION.md §2.4). Colours, type and spacing
 * come from `useTheme()`, so a new direction is applied in `mobile/src/design` only.
 *
 * Rule: volt (`variant="primary"`) is for the one primary action in an area. Everything else is
 * secondary, quiet or destructive.
 */

export function Screen({
  title,
  eyebrow,
  trailing,
  children,
}: PropsWithChildren<{
  title: string;
  /** Small line above the title ("Good evening"). */
  eyebrow?: string;
  /** A control at the right of the title row (an icon button). */
  trailing?: ReactNode;
}>) {
  const t = useTheme();
  const scroll = useRef<ScrollView>(null);
  const reveal = useKeepFocusedFieldVisible(scroll);
  return (
    <SafeAreaView
      edges={["top", "left", "right"]}
      style={{ flex: 1, backgroundColor: t.color.background }}
    >
      <KeyboardReveal.Provider value={reveal}>
      <ScrollView
        ref={scroll}
        contentContainerStyle={{
          padding: t.space.m,
          gap: t.space.m,
          paddingBottom: t.space.xxl,
        }}
        keyboardShouldPersistTaps="handled"
        // Keeps the focused field above the keyboard on every screen (Quinn: Teams).
        automaticallyAdjustKeyboardInsets
      >
        <View
          style={{
            flexDirection: "row",
            alignItems: "flex-end",
            gap: t.space.s,
            marginBottom: t.space.xxs,
          }}
        >
          <View style={{ flex: 1, gap: 2 }}>
            {!!eyebrow && (
              <Text style={[t.type.callout, { color: t.color.textSecondary }]}>
                {eyebrow}
              </Text>
            )}
            <Text
              accessibilityRole="header"
              accessibilityLabel={title}
              numberOfLines={2}
              adjustsFontSizeToFit
              minimumFontScale={0.6}
              {...wholeWords}
              style={[t.type.largeTitle, { color: t.color.textPrimary }]}
            >
              {title}
            </Text>
          </View>
          {trailing}
        </View>
        {children}
      </ScrollView>
      </KeyboardReveal.Provider>
    </SafeAreaView>
  );
}

export function Card({
  title,
  micro,
  microColor,
  stripe,
  style,
  focusOnMount = false,
  children,
}: PropsWithChildren<{
  /** Moves VoiceOver focus to the title when the card appears (opened panels, A11Y M7). */
  focusOnMount?: boolean;
  title?: string;
  /** Uppercase label above the title ("LIVE MATCH", "TRAINING FOCUS"). */
  micro?: string;
  microColor?: string;
  /** 4 pt identity stripe on the left edge (team colour). Never volt. */
  stripe?: string;
  style?: StyleProp<ViewStyle>;
}>) {
  const t = useTheme();
  const heading = useRef<Text>(null);
  useEffect(() => {
    if (focusOnMount) focusOn(heading.current);
  }, [focusOnMount]);
  return (
    <View
      style={[
        {
          padding: t.space.m,
          gap: t.space.s,
          borderRadius: t.radius.card,
          borderCurve: "continuous",
          backgroundColor: t.color.surface,
          borderWidth: 1,
          borderColor: t.color.stroke,
          overflow: "hidden",
        },
        !t.dark && {
          shadowColor: t.color.textPrimary,
          shadowOpacity: 0.08,
          shadowRadius: 8,
          shadowOffset: { width: 0, height: 2 },
          elevation: 1,
        },
        style,
      ]}
    >
      {!!stripe && (
        <View
          style={{
            position: "absolute",
            left: 0,
            top: 0,
            bottom: 0,
            width: 4,
            backgroundColor: stripe,
          }}
        />
      )}
      {(!!micro || !!title) && (
        <View style={{ gap: 2 }}>
          {!!micro && <MicroLabel color={microColor}>{micro}</MicroLabel>}
          {!!title && (
            <Text
              ref={heading}
              accessibilityRole="header"
              accessibilityLabel={title}
              numberOfLines={4}
              ellipsizeMode="tail"
              {...wholeWords}
              style={[t.type.title2, { color: t.color.textPrimary }]}
            >
              {title}
            </Text>
          )}
        </View>
      )}
      {children}
    </View>
  );
}

type Tone = "primary" | "secondary" | "tertiary" | "warning" | "accent";

export function Body({
  children,
  tone = "secondary",
  size = "body",
  style,
}: PropsWithChildren<{
  tone?: Tone;
  size?: "body" | "callout" | "caption" | "headline";
  style?: StyleProp<TextStyle>;
}>) {
  const t = useTheme();
  const color = {
    primary: t.color.textPrimary,
    secondary: t.color.textSecondary,
    tertiary: t.color.textTertiary,
    warning: t.color.warning,
    accent: t.color.accent,
  }[tone];
  return <Text {...wholeWords} style={[t.type[size], { color }, style]}>{children}</Text>;
}

export function MicroLabel({
  children,
  color,
}: PropsWithChildren<{ color?: string }>) {
  const t = useTheme();
  return (
    <Text {...wholeWords} style={[t.type.micro, { color: color ?? t.color.textTertiary }]}>
      {children}
    </Text>
  );
}

export function SectionHeader({
  title,
  trailing,
}: {
  title: string;
  trailing?: string;
}) {
  const t = useTheme();
  return (
    <View
      style={{
        flexDirection: "row",
        flexWrap: "wrap",
        alignItems: "baseline",
        justifyContent: "space-between",
        gap: t.space.xs,
        marginTop: t.space.xs,
      }}
    >
      <Text
        accessibilityRole="header"
        style={[t.type.title2, { color: t.color.textPrimary }]}
      >
        {title}
      </Text>
      {!!trailing && (
        <Text style={[t.type.caption, { color: t.color.textSecondary }]}>
          {trailing}
        </Text>
      )}
    </View>
  );
}

export type ButtonVariant = "primary" | "secondary" | "quiet" | "destructive";

export function Button({
  title,
  onPress,
  disabled = false,
  selected,
  variant = "secondary",
  icon,
  accessibilityLabel,
  accessibilityHint,
  loading = false,
}: {
  title: string;
  onPress: () => void;
  disabled?: boolean;
  /**
   * Work in progress after a tap: a spinner on the button and "busy" for VoiceOver, so an
   * action never looks like it did nothing (panel #8). The button ignores taps meanwhile.
   */
  loading?: boolean;
  /** For choice-like buttons: shown as a selected chip and announced as selected. */
  selected?: boolean;
  variant?: ButtonVariant;
  icon?: IconName;
  accessibilityLabel?: string;
  accessibilityHint?: string;
}) {
  const t = useTheme(),
    c = t.color;
  const look = {
    primary: { bg: c.accent, fg: c.onAccent, border: c.accent, h: target.primary },
    secondary: { bg: c.surface, fg: c.textPrimary, border: c.strokeStrong, h: target.min },
    quiet: { bg: "transparent", fg: c.accent, border: "transparent", h: target.min },
    destructive: { bg: c.surface, fg: c.wicket, border: c.wicket, h: target.min },
  }[variant];
  // Disabled stays at full opacity: an outline with secondary text (4.5:1 in every palette).
  const shown = disabled
    ? {
        ...look,
        bg: variant === "quiet" ? "transparent" : c.surface,
        fg: c.textSecondary,
        border: variant === "quiet" ? "transparent" : c.stroke,
      }
    : look;
  const isSelected = !!selected;
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={accessibilityLabel ?? title}
      accessibilityHint={accessibilityHint}
      accessibilityState={{
        disabled,
        busy: loading || undefined,
        selected: selected === undefined ? undefined : isSelected,
      }}
      disabled={disabled}
      onPress={loading ? undefined : onPress}
      style={({ pressed }) => [
        {
          minHeight: look.h,
          paddingHorizontal: t.space.m,
          paddingVertical: t.space.xs,
          borderRadius: t.radius.control,
          borderCurve: "continuous",
          backgroundColor: isSelected ? c.surfaceHigh : shown.bg,
          borderWidth: isSelected ? 2 : 1,
          borderStyle: disabled && variant !== "quiet" ? "dashed" : "solid",
          borderColor: isSelected ? c.accent : disabled ? c.strokeStrong : shown.border,
          flexDirection: "row",
          alignItems: "center",
          justifyContent: variant === "quiet" ? "flex-start" : "center",
          gap: t.space.xs,
          opacity: pressed && !disabled ? 0.75 : 1,
          transform: [{ scale: pressed && !disabled ? 0.98 : 1 }],
        },
      ]}
    >
      {isSelected && <Icon name="check" size={18} color={c.accent} />}
      {loading && <ActivityIndicator size="small" color={shown.fg} />}
      {!!icon && !isSelected && !loading && <Icon name={icon} size={20} color={shown.fg} />}
      <Text
        {...wholeWords}
        style={[
          variant === "primary" ? t.type.headline : t.type.callout,
          {
            color: isSelected ? c.textPrimary : shown.fg,
            fontWeight: "600",
            textAlign: "center",
            flexShrink: 1,
          },
        ]}
      >
        {title}
      </Text>
    </Pressable>
  );
}

/**
 * A header action. With `text` it shows the icon and a short visible word ("Import", "More"),
 * so nobody has to guess what a bare icon does (panel #10). At the accessibility text sizes
 * there's no room for the word, so it becomes a round icon button; the spoken `label` (which
 * starts with the word, WCAG 2.5.3) and `hint` are there at every size.
 */
export function IconButton({
  icon,
  label,
  text,
  hint,
  onPress,
  disabled = false,
}: {
  icon: IconName;
  /** What VoiceOver says. Required, even when `text` is shown. */
  label: string;
  /** A short visible word next to the icon (one word is best). */
  text?: string;
  /** What happens on tap, for VoiceOver ("Opens Share & import"). */
  hint?: string;
  onPress: () => void;
  disabled?: boolean;
}) {
  const t = useTheme();
  // The word stays through every standard size, xxxLarge included (Maya on 4e), and gives way
  // only at the accessibility sizes, where the header has no room.
  const fontScale = useFontScale();
  const showText = !!text && fontScale <= accessibilityTextAt;
  const color = disabled ? t.color.textSecondary : t.color.textPrimary;
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={label}
      accessibilityHint={hint}
      accessibilityState={{ disabled }}
      disabled={disabled}
      onPress={onPress}
      hitSlop={4}
      style={({ pressed }) => ({
        minWidth: 44,
        height: 44,
        borderRadius: 22,
        flexDirection: "row",
        gap: 6,
        paddingHorizontal: showText ? t.space.s : 0,
        alignItems: "center",
        justifyContent: "center",
        backgroundColor: t.color.surface,
        borderWidth: 1,
        borderColor: t.color.stroke,
        opacity: pressed && !disabled ? 0.7 : 1,
      })}
    >
      <Icon name={icon} size={showText ? 18 : 22} color={color} />
      {showText && (
        <Text
          {...wholeWords}
          numberOfLines={1}
          maxFontSizeMultiplier={accessibilityTextAt}
          style={[t.type.callout, { color, fontWeight: "600" }]}
        >
          {text}
        </Text>
      )}
    </Pressable>
  );
}

export function Field({
  label,
  value,
  onChangeText,
  keyboardType,
  error,
  ...rest
}: {
  label: string;
  value: string;
  onChangeText: (value: string) => void;
  /** What's wrong with this field, shown under it and read with it ("Give the team a name"). */
  error?: string;
  autoFocus?: boolean;
  onSubmitEditing?: TextInputProps["onSubmitEditing"];
  submitBehavior?: TextInputProps["submitBehavior"];
  maxLength?: number;
  multiline?: boolean;
  placeholder?: string;
  keyboardType?: KeyboardTypeOptions;
  inputMode?: TextInputProps["inputMode"];
  textContentType?: TextInputProps["textContentType"];
  autoComplete?: TextInputProps["autoComplete"];
  returnKeyType?: TextInputProps["returnKeyType"];
  autoCapitalize?: TextInputProps["autoCapitalize"];
}) {
  const t = useTheme();
  const revealOnFocus = useRevealOnFocus();
  return (
    <View style={{ gap: 6 }}>
      {/* The input carries the label for screen readers, so this copy is hidden. */}
      <Text
        importantForAccessibility="no"
        accessibilityElementsHidden
        style={[t.type.caption, { color: t.color.textSecondary }]}
      >
        {label}
      </Text>
      <TextInput
        accessibilityLabel={label}
        accessibilityHint={error || undefined}
        aria-invalid={!!error}
        value={value}
        onChangeText={onChangeText}
        onFocus={revealOnFocus}
        keyboardType={keyboardType}
        placeholderTextColor={t.color.textTertiary}
        style={[
          t.type.body,
          {
            paddingHorizontal: t.space.s,
            paddingVertical: t.space.s,
            minHeight: target.min,
            color: t.color.textPrimary,
            backgroundColor: t.color.backgroundRaised,
            borderRadius: t.radius.control,
            borderWidth: error ? 2 : 1,
            borderColor: error ? t.color.wicket : t.color.strokeStrong,
          },
        ]}
        {...rest}
      />
      {!!error && (
        <Text
          importantForAccessibility="no"
          accessibilityElementsHidden
          style={[t.type.caption, { color: t.color.wicket }]}
        >
          {error}
        </Text>
      )}
    </View>
  );
}

/** A whole-number field with the number pad. */
export function NumberField(props: Parameters<typeof Field>[0]) {
  return <Field keyboardType="number-pad" inputMode="numeric" {...props} />;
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
  const t = useTheme();
  return (
    <View
      accessibilityRole="radiogroup"
      accessibilityLabel={label}
      style={{ gap: t.space.xs }}
    >
      <MicroLabel>{label}</MicroLabel>
      <View style={{ flexDirection: "row", flexWrap: "wrap", gap: t.space.xs }}>
        {values.map((v) => (
          <Chip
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

/** A filter or choice chip: outlined, or filled with a volt outline and a tick when selected. */
export function Chip({
  title,
  selected,
  onPress,
  disabled = false,
  accessibilityLabel,
}: {
  title: string;
  selected: boolean;
  onPress: () => void;
  disabled?: boolean;
  accessibilityLabel?: string;
}) {
  const t = useTheme(),
    c = t.color;
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={accessibilityLabel ?? title}
      accessibilityState={{ selected, disabled }}
      disabled={disabled}
      onPress={onPress}
      style={({ pressed }) => ({
        minHeight: target.min,
        paddingHorizontal: t.space.s,
        borderRadius: t.radius.control,
        borderCurve: "continuous",
        flexDirection: "row",
        alignItems: "center",
        gap: 6,
        backgroundColor: selected ? c.surfaceHigh : c.surface,
        borderWidth: selected ? 2 : 1,
        borderColor: selected ? c.accent : c.strokeStrong,
        borderStyle: disabled && !selected ? "dashed" : "solid",
        opacity: pressed && !disabled ? 0.75 : 1,
      })}
    >
      {selected && <Icon name="check" size={16} color={c.accent} />}
      <Text
        {...wholeWords}
        style={[
          t.type.callout,
          {
            color: disabled && !selected ? c.textSecondary : c.textPrimary,
            fontWeight: selected ? "600" : "500",
            flexShrink: 1,
          },
        ]}
      >
        {title}
      </Text>
    </Pressable>
  );
}

/** An on/off setting as a real switch, with the state spoken by the platform. */
export function Toggle({
  label,
  value,
  onValueChange,
  disabled = false,
  caption,
}: {
  label: string;
  value: boolean;
  onValueChange: (value: boolean) => void;
  disabled?: boolean;
  caption?: string;
}) {
  const t = useTheme();
  // The whole row toggles, not just the switch (panel #9: the Sunlight switch answered on half
  // its row). The Switch stays the one accessible element, so VoiceOver reads it once.
  return (
    <Pressable
      accessible={false}
      disabled={disabled}
      onPress={() => onValueChange(!value)}
      style={({ pressed }) => ({
        flexDirection: "row",
        alignItems: "center",
        gap: t.space.s,
        minHeight: target.min,
        opacity: pressed && !disabled ? 0.8 : 1,
      })}
    >
      <View style={{ flex: 1, gap: 2 }} importantForAccessibility="no-hide-descendants" accessibilityElementsHidden>
        <Text style={[t.type.body, { color: t.color.textPrimary }]}>{label}</Text>
        {!!caption && (
          <Text style={[t.type.caption, { color: t.color.textSecondary }]}>{caption}</Text>
        )}
      </View>
      <Switch
        accessibilityLabel={label}
        accessibilityHint={caption}
        value={value}
        onValueChange={onValueChange}
        disabled={disabled}
        trackColor={{ true: t.color.accent, false: t.color.strokeStrong }}
        thumbColor={t.dark && value ? t.color.onAccent : undefined}
        ios_backgroundColor={t.color.strokeStrong}
      />
    </Pressable>
  );
}

/** A show/hide row with its expanded state spoken. */
export function Disclosure({
  title,
  expanded,
  onToggle,
  disabled = false,
}: {
  title: string;
  expanded: boolean;
  onToggle: () => void;
  disabled?: boolean;
}) {
  const t = useTheme();
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={title}
      accessibilityState={{ expanded, disabled }}
      disabled={disabled}
      onPress={onToggle}
      style={({ pressed }) => ({
        minHeight: target.min,
        flexDirection: "row",
        alignItems: "center",
        gap: t.space.xs,
        opacity: pressed && !disabled ? 0.7 : 1,
      })}
    >
      <Text
        style={[
          t.type.headline,
          { color: disabled ? t.color.textSecondary : t.color.textPrimary, flex: 1 },
        ]}
      >
        {title}
      </Text>
      <View style={{ transform: [{ rotate: expanded ? "90deg" : "0deg" }] }}>
        <Icon name="chevronRight" size={20} color={t.color.textSecondary} />
      </View>
    </Pressable>
  );
}

export function ErrorText({ message }: { message: string }) {
  const t = useTheme();
  useEffect(() => {
    announce(message);
  }, [message]);
  if (!message) return null;
  return (
    <View
      accessible
      accessibilityRole="alert"
      accessibilityLiveRegion="polite"
      accessibilityLabel={message}
      style={{
        flexDirection: "row",
        gap: t.space.xs,
        alignItems: "flex-start",
        padding: t.space.s,
        borderRadius: t.radius.control,
        backgroundColor: withAlpha(t.color.warning, 0.12),
        borderWidth: 1,
        borderColor: withAlpha(t.color.warning, 0.4),
      }}
    >
      <Text style={[t.type.headline, { color: t.color.warning }]}>!</Text>
      <Text style={[t.type.callout, { color: t.color.textPrimary, flex: 1 }]}>
        {message}
      </Text>
    </View>
  );
}

/** One big number per block, with a micro label and a caption. */
export function StatBlock({
  label,
  value,
  caption,
  size = "number",
  accessibilityLabel,
}: {
  label: string;
  value: string;
  caption?: string;
  size?: "display" | "number";
  accessibilityLabel?: string;
}) {
  const t = useTheme();
  return (
    <View
      accessible
      accessibilityLabel={accessibilityLabel ?? `${label}: ${value === "—" ? "not yet" : value}${caption ? `, ${caption}` : ""}`}
      style={{ gap: 2, minWidth: 72 }}
    >
      <MicroLabel>{label}</MicroLabel>
      <Text
        {...wholeWords}
        style={[t.type[size], { color: t.color.textPrimary }]}
      >
        {value}
      </Text>
      {!!caption && (
        <Text style={[t.type.caption, { color: t.color.textSecondary }]}>{caption}</Text>
      )}
    </View>
  );
}

/** A tappable row: leading icon, title and caption, trailing value and chevron. 56 pt tall. */
export function ListRow({
  title,
  caption,
  icon,
  iconColor,
  leading,
  trailing,
  onPress,
  disabled = false,
  accessibilityLabel,
  accessibilityHint,
}: {
  title: string;
  caption?: string;
  icon?: IconName;
  iconColor?: string;
  leading?: ReactNode;
  trailing?: ReactNode;
  onPress?: () => void;
  disabled?: boolean;
  accessibilityLabel?: string;
  accessibilityHint?: string;
}) {
  const t = useTheme(),
    c = t.color,
    tint = iconColor ?? c.textPrimary,
    large = useLargeText();
  return (
    <Pressable
      accessibilityRole={onPress ? "button" : undefined}
      accessibilityLabel={accessibilityLabel ?? (caption ? `${title}, ${caption}` : title)}
      accessibilityHint={accessibilityHint}
      accessibilityState={onPress ? { disabled } : undefined}
      disabled={disabled || !onPress}
      onPress={onPress}
      style={({ pressed }) => ({
        minHeight: 56,
        flexDirection: "row",
        alignItems: "center",
        gap: t.space.s,
        padding: t.space.s,
        borderRadius: t.radius.card,
        borderCurve: "continuous",
        backgroundColor: pressed ? c.surfaceHigh : c.surface,
        borderWidth: 1,
        borderColor: c.stroke,
        borderStyle: disabled ? "dashed" : "solid",
      })}
    >
      {leading ??
        (icon && (
          <View
            style={{
              width: 40,
              height: 40,
              borderRadius: 12,
              alignItems: "center",
              justifyContent: "center",
              backgroundColor: withAlpha(tint, 0.14),
            }}
          >
            <Icon name={icon} size={20} color={tint} />
          </View>
        ))}
      <View style={{ flex: 1, gap: 2 }}>
        <Text
          {...wholeWords}
          style={[t.type.headline, { color: disabled ? c.textSecondary : c.textPrimary }]}
        >
          {title}
        </Text>
        {!!caption && (
          <Text {...wholeWords} style={[t.type.caption, { color: c.textSecondary }]}>
            {caption}
          </Text>
        )}
        {/* At large text the value sits under the title so neither is squeezed. */}
        {large && trailing}
      </View>
      {!large && trailing}
      {!!onPress && <Icon name="chevronRight" size={16} color={c.textTertiary} />}
    </Pressable>
  );
}

/** Small capsule tags. Simulated/example data is always blue (DESIGN.md honesty rules). */
export function Tag({
  kind,
  text,
}: {
  kind: "simulated" | "example" | "beta" | "live" | "edited" | "neutral";
  text?: string;
}) {
  const t = useTheme(),
    c = t.color;
  const tint = {
    simulated: c.simulated,
    example: c.simulated,
    beta: c.textSecondary,
    live: c.wicket,
    edited: c.warning,
    neutral: c.textSecondary,
  }[kind];
  const words =
    text ??
    {
      simulated: "Simulated",
      example: "Example data",
      beta: "Beta",
      live: "Live",
      edited: "Edited",
      neutral: "",
    }[kind];
  return (
    <View
      accessible
      accessibilityLabel={
        kind === "simulated" ? "Simulated analysis. Not based on your real batting." : words
      }
      style={{
        alignSelf: "flex-start",
        flexDirection: "row",
        alignItems: "center",
        gap: 6,
        paddingHorizontal: 8,
        paddingVertical: 4,
        borderRadius: 999,
        backgroundColor: withAlpha(tint, 0.14),
      }}
    >
      {kind === "live" && (
        <View style={{ width: 8, height: 8, borderRadius: 2, backgroundColor: tint }} />
      )}
      <Text style={[t.type.micro, { color: tint }]}>{words}</Text>
    </View>
  );
}

/**
 * "Fresh pitch" empty state: the hero strip, one sentence and at most one action. Never a fake
 * example score or a ghosted preview with made-up numbers.
 */
export function EmptyState({
  title,
  message,
  art = "strip",
  children,
}: PropsWithChildren<{
  title: string;
  message: string;
  /** A different drawing per screen; the strip by default. */
  art?: EmptyArtKind;
}>) {
  const t = useTheme();
  return (
    <View
      style={{
        alignItems: "center",
        gap: t.space.s,
        paddingVertical: t.space.l,
        paddingHorizontal: t.space.m,
        borderRadius: t.radius.card,
        backgroundColor: t.color.surface,
        borderWidth: 1,
        borderColor: t.color.stroke,
      }}
    >
      <EmptyArt kind={art} size={art === "strip" ? 120 : 104} />
      <Text
        accessibilityRole="header"
        style={[t.type.headline, { color: t.color.textPrimary, textAlign: "center" }]}
      >
        {title}
      </Text>
      <Text style={[t.type.callout, { color: t.color.textSecondary, textAlign: "center" }]}>
        {message}
      </Text>
      {!!children && <View style={{ alignSelf: "stretch", gap: t.space.xs }}>{children}</View>}
    </View>
  );
}

/** Lays children out in a row that wraps (button and stat rows at large text sizes). */
export function Row({
  children,
  gap,
  style,
  stackWhenLarge = false,
  testID,
}: PropsWithChildren<{
  testID?: string;
  gap?: number;
  style?: StyleProp<ViewStyle>;
  /** Lay the children out full width, one under another, at large text (buttons, tiles). */
  stackWhenLarge?: boolean;
}>) {
  const t = useTheme();
  const stack = useLargeText() && stackWhenLarge;
  return (
    <View
      testID={testID}
      style={[
        { flexDirection: "row", flexWrap: "wrap", gap: gap ?? t.space.xs, alignItems: "center" },
        style,
        stack && { flexDirection: "column", flexWrap: "nowrap", alignItems: "stretch" },
      ]}
    >
      {children}
    </View>
  );
}

/**
 * A segmented control ("Pitch map · Deliveries · Skills"). Each segment is a 48 pt button
 * with its selected state spoken; the row wraps at large text sizes.
 */
export function Segmented<T extends string>({
  label,
  values,
  selected,
  onSelect,
}: {
  label: string;
  values: readonly { id: T; name: string }[];
  selected: T;
  onSelect: (id: T) => void;
}) {
  const t = useTheme(),
    c = t.color,
    large = useLargeText();
  return (
    <View
      accessibilityRole="tablist"
      accessibilityLabel={label}
      style={{
        flexDirection: large ? "column" : "row",
        flexWrap: "wrap",
        padding: 4,
        gap: 4,
        borderRadius: t.radius.control + 4,
        backgroundColor: c.surfaceHigh,
      }}
    >
      {values.map((v) => {
        const on = v.id === selected;
        return (
          <Pressable
            key={v.id}
            accessibilityRole="tab"
            accessibilityLabel={v.name}
            accessibilityState={{ selected: on }}
            onPress={() => onSelect(v.id)}
            style={({ pressed }) => ({
              flexGrow: 1,
              minHeight: target.min - 4,
              paddingHorizontal: t.space.s,
              alignItems: "center",
              justifyContent: "center",
              borderRadius: t.radius.control,
              backgroundColor: on ? c.surface : "transparent",
              borderWidth: on ? 1 : 0,
              borderColor: c.stroke,
              opacity: pressed ? 0.75 : 1,
            })}
          >
            <Text
              style={[
                t.type.callout,
                { color: on ? c.textPrimary : c.textSecondary, fontWeight: on ? "700" : "500" },
              ]}
            >
              {v.name}
            </Text>
          </Pressable>
        );
      })}
    </View>
  );
}

/** A short numbered guide ("1 Set up · 2 Record · 3 Analyse"): steps with an icon each. */
export function StepGuide({
  steps,
}: {
  steps: readonly { icon: IconName; title: string; caption: string }[];
}) {
  const t = useTheme(),
    c = t.color;
  return (
    <View style={{ gap: t.space.s }}>
      {steps.map((step, i) => (
        <View
          key={step.title}
          accessible
          accessibilityLabel={`Step ${i + 1} of ${steps.length}: ${step.title}. ${step.caption}`}
          style={{ flexDirection: "row", gap: t.space.s, alignItems: "flex-start" }}
        >
          <View
            style={{
              width: 40,
              height: 40,
              borderRadius: 20,
              alignItems: "center",
              justifyContent: "center",
              backgroundColor: c.surfaceHigh,
            }}
          >
            <Icon name={step.icon} size={22} color={c.textPrimary} />
          </View>
          <View style={{ flex: 1, gap: 2 }}>
            <Text style={[t.type.headline, { color: c.textPrimary }]}>
              {`${i + 1}. ${step.title}`}
            </Text>
            <Text style={[t.type.callout, { color: c.textSecondary }]}>{step.caption}</Text>
          </View>
        </View>
      ))}
    </View>
  );
}

/** True while VoiceOver or TalkBack is running. */
export function useScreenReader(): boolean {
  const [on, setOn] = useStateSafe(false);
  useEffect(() => {
    let live = true;
    void AccessibilityInfo.isScreenReaderEnabled()
      .then((v) => {
        if (live) setOn(v);
      })
      .catch(() => {});
    const sub = AccessibilityInfo.addEventListener("screenReaderChanged", setOn);
    return () => {
      live = false;
      sub?.remove();
    };
  }, [setOn]);
  return on;
}
