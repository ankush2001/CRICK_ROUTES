import { useEffect } from "react";
import { AppState, Text } from "react-native";
import { retryCloudSync } from "../data/cloudSync";
import { Tabs } from "expo-router";
import { StatusBar } from "expo-status-bar";
import { SafeAreaProvider } from "react-native-safe-area-context";
import { largeTextAt, useFontScale, useTheme } from "../design";
import { Icon, type IconName } from "../components/Icon";
import { tabs } from "../navigation";

const hidden = [
  "dismissals",
  "live-capture",
  "speed-gun",
  "contacts",
  "settings",
  "share",
  "cloud",
  "first-match",
] as const;

export default function Layout() {
  const t = useTheme();
  // Above the 1.3x cap the tab bar shows icons only (each keeps its spoken name), so labels
  // never break mid-word ("Matc/hes", panel #4).
  const iconsOnly = useFontScale() > largeTextAt;
  useEffect(() => {
    const retry = () => {
      void retryCloudSync().catch(() => {
        /* persisted cloud status is visible on its screen */
      });
    };
    retry();
    const sub = AppState.addEventListener("change", (state) => {
      if (state === "active") retry();
    });
    return () => sub.remove();
  }, []);
  return (
    <SafeAreaProvider>
      <StatusBar style={t.dark ? "light" : "dark"} />
      <Tabs
        screenOptions={{
          headerShown: false,
          sceneStyle: { backgroundColor: t.color.background },
          tabBarActiveTintColor: t.color.accent,
          tabBarInactiveTintColor: t.color.textSecondary,
          tabBarStyle: {
            backgroundColor: t.color.backgroundRaised,
            borderTopColor: t.color.stroke,
          },
          tabBarLabelStyle: { fontSize: 12, fontWeight: "600" },
          tabBarAllowFontScaling: true,
          tabBarShowLabel: !iconsOnly,
        }}
      >
        {tabs.map((tab) => (
          <Tabs.Screen
            key={tab.route}
            name={tab.route}
            options={{
              title: tab.title,
              tabBarAccessibilityLabel: tab.title,
              // Labels grow with text size but stop at 1.3x so "Analysis" never truncates (A11Y S2).
              tabBarLabel: ({ color }) => (
                <Text
                  maxFontSizeMultiplier={1.3}
                  numberOfLines={1}
                  style={{ color: String(color), fontSize: 12, fontWeight: "600" }}
                >
                  {tab.title}
                </Text>
              ),
              tabBarIcon: ({ color, focused }) => (
                <Icon name={tab.icon as IconName} color={String(color)} filled={focused} size={iconsOnly ? 30 : 26} />
              ),
            }}
          />
        ))}
        {hidden.map((name) => (
          <Tabs.Screen key={name} name={name} options={{ href: null }} />
        ))}
      </Tabs>
    </SafeAreaProvider>
  );
}
