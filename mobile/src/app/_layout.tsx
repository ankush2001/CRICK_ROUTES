import { useEffect } from "react";
import { AppState } from "react-native";
import { retryCloudSync } from "../data/cloudSync";
import { Tabs } from "expo-router";
import { StatusBar } from "expo-status-bar";
import { SafeAreaProvider } from "react-native-safe-area-context";
import { colors } from "../design/tokens";
export default function Layout() {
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
      <StatusBar style="light" />
      <Tabs
        screenOptions={{
          headerShown: false,
          tabBarActiveTintColor: colors.accent,
          tabBarInactiveTintColor: colors.textSecondary,
          tabBarStyle: { backgroundColor: colors.backgroundRaised },
          tabBarLabelStyle: { fontSize: 13 },
          tabBarIcon: () => null,
        }}
      >
        <Tabs.Screen name="index" options={{ title: "Home" }} />
        <Tabs.Screen name="analysis" options={{ title: "Analysis" }} />
        <Tabs.Screen name="matches" options={{ title: "Matches" }} />
        <Tabs.Screen name="teams" options={{ title: "Teams" }} />
        <Tabs.Screen name="dismissals" options={{ href: null }} />
        <Tabs.Screen name="live-capture" options={{ href: null }} />
        <Tabs.Screen name="speed-gun" options={{ href: null }} />
        <Tabs.Screen name="contacts" options={{ href: null }} />
        <Tabs.Screen name="settings" options={{ href: null }} />
        <Tabs.Screen name="share" options={{ href: null }} />
        <Tabs.Screen name="cloud" options={{ href: null }} />
        <Tabs.Screen name="me" options={{ title: "Me" }} />
      </Tabs>
    </SafeAreaProvider>
  );
}
