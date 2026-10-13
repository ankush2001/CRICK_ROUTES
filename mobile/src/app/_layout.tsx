import { useEffect } from "react";
import { AppState } from "react-native";
import { retryCloudSync } from "../data/cloudSync";
import { Tabs } from "expo-router";
import { StatusBar } from "expo-status-bar";
import { SafeAreaProvider } from "react-native-safe-area-context";
import { useTheme } from "../design";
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
] as const;

export default function Layout() {
  const t = useTheme();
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
        }}
      >
        {tabs.map((tab) => (
          <Tabs.Screen
            key={tab.route}
            name={tab.route}
            options={{
              title: tab.title,
              tabBarAccessibilityLabel: tab.title,
              tabBarIcon: ({ color, focused }) => (
                <Icon name={tab.icon as IconName} color={String(color)} filled={focused} size={26} />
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
