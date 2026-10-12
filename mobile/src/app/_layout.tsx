import { Tabs } from "expo-router";
import { StatusBar } from "expo-status-bar";
import { SafeAreaProvider } from "react-native-safe-area-context";
import { colors } from "../design/tokens";
export default function Layout() {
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
        <Tabs.Screen name="me" options={{ title: "Me" }} />
      </Tabs>
    </SafeAreaProvider>
  );
}
