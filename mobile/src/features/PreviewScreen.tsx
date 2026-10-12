import React, { useEffect, useState, useRef } from "react";
import {
  ActivityIndicator,
  Alert,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  View,
} from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { router } from "expo-router";
import { colors as c } from "../design/tokens";
import { type Destination } from "../navigation";
import { database } from "../data/database";
import type { Team } from "../data/teamRepository";
import sample from "../../../contract/fixtures/session-nets-pace-rhb.json";
function Card({ title, children }: React.PropsWithChildren<{ title: string }>) {
  return (
    <View style={s.card}>
      <Text style={s.cardTitle}>{title}</Text>
      {children}
    </View>
  );
}
function Body({ children }: React.PropsWithChildren) {
  return <Text style={s.body}>{children}</Text>;
}
function Button({
  title,
  onPress,
  disabled = false,
}: {
  title: string;
  onPress: () => void;
  disabled?: boolean;
}) {
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityState={{ disabled }}
      disabled={disabled}
      onPress={onPress}
      style={[s.button, disabled && { opacity: 0.5 }]}
    >
      <Text style={s.buttonText}>{title}</Text>
    </Pressable>
  );
}
function Teams() {
  const [teams, setTeams] = useState<Team[]>([]),
    [name, setName] = useState(""),
    [shortName, setShortName] = useState(""),
    [loading, setLoading] = useState(true),
    [saving, setSaving] = useState(false),
    [error, setError] = useState("");
  async function refresh() {
    setLoading(true);
    setError("");
    try {
      setTeams(await (await database()).teams.list());
    } catch {
      setError("Unable to read teams from this phone. Retry to reload.");
    } finally {
      setLoading(false);
    }
  }
  useEffect(() => {
    let active = true;
    database()
      .then((db) => db.teams.list())
      .then((rows) => {
        if (active) setTeams(rows);
      })
      .catch(() => {
        if (active)
          setError("Unable to read teams from this phone. Retry to reload.");
      })
      .finally(() => {
        if (active) setLoading(false);
      });
    return () => {
      active = false;
    };
  }, []);
  const savingRef = useRef(false);
  async function save() {
    if (savingRef.current) return;
    savingRef.current = true;
    setSaving(true);
    setError("");
    try {
      const repo = (await database()).teams;
      await repo.create({
        id: `team_${Date.now()}_${Math.random().toString(36).slice(2)}`,
        name,
        shortName,
      });
      setName("");
      setShortName("");
      setTeams(await repo.list());
    } catch (e) {
      setError(
        e instanceof Error ? e.message : "Unable to save this team. Try again.",
      );
    } finally {
      savingRef.current = false;
      setSaving(false);
    }
  }
  return (
    <>
      <Card title="Your teams">
        <Body>
          Saved on this phone. Cloud sync is not connected in this migration
          build.
        </Body>
        {loading ? (
          <ActivityIndicator color={c.accent} />
        ) : teams.length ? (
          teams.map((t) => (
            <View style={s.row} key={t.id}>
              <Text style={s.teamCode}>{t.shortName}</Text>
              <Text style={s.body}>{t.name}</Text>
            </View>
          ))
        ) : (
          <Body>No teams yet. Add your first team below.</Body>
        )}
        {!!error && (
          <>
            <Text accessibilityRole="alert" style={s.error}>
              {error}
            </Text>
            <Button title="Retry loading" onPress={() => void refresh()} />
          </>
        )}
      </Card>
      <Card title="Create a team">
        <TextInput
          accessibilityLabel="Team name"
          placeholder="Team name"
          placeholderTextColor={c.textSecondary}
          value={name}
          onChangeText={setName}
          maxLength={80}
          style={s.input}
        />
        <TextInput
          accessibilityLabel="Team abbreviation"
          placeholder="Abbreviation, e.g. CR"
          placeholderTextColor={c.textSecondary}
          value={shortName}
          onChangeText={setShortName}
          autoCapitalize="characters"
          maxLength={6}
          style={s.input}
        />
        <Button
          disabled={saving || loading || !name.trim() || !shortName.trim()}
          title={saving ? "Saving…" : "Save team"}
          onPress={() => void save()}
        />
      </Card>
    </>
  );
}
function Content({
  tab,
  go,
}: {
  tab: Destination;
  go: (d: Destination) => void;
}) {
  if (tab === "Teams") return <Teams />;
  if (tab === "Home")
    return (
      <>
        <Text style={s.hero}>Your next innings starts here.</Text>
        <Body>
          Practice with purpose. Keep every delivery connected to the evidence.
        </Body>
        <Card title="Build your squad">
          <Body>
            Create teams on this phone while the shared mobile app takes shape.
          </Body>
          <Button title="Open teams" onPress={() => go("Teams")} />
        </Card>
        <Card title="Migration preview">
          <Body>
            Team storage and sample analysis are available. Scoring, sign-in,
            video capture and real analytics are still being migrated. Keep
            using the existing app for matches.
          </Body>
        </Card>
      </>
    );
  if (tab === "Analysis")
    return (
      <>
        <Card title="Sample session">
          <Text style={s.badge}>SIMULATED ANALYSIS</Text>
          <Body>
            This bundled fixture is sample data. It does not describe your
            batting.
          </Body>
          <Text style={s.hero}>{sample.deliveries.length} deliveries</Text>
          <Body>
            Engine: {sample.engine.id} · Contract {sample.analysisVersion}
          </Body>
        </Card>
        <Card title="Delivery timeline">
          {sample.deliveries.map((d, i) => (
            <View key={d.id} style={s.row}>
              <Text style={s.teamCode}>{i + 1}</Text>
              <Body>{d.id}</Body>
            </View>
          ))}
        </Card>
      </>
    );
  if (tab === "Matches")
    return (
      <Card title="Scoring migration in progress">
        <Body>
          The original scoring engine includes corrections, house rules and
          crash recovery. The shared engine must pass those checks before you
          can score matches here.
        </Body>
      </Card>
    );
  return (
    <>
      <Card title="Crick Routes">
        <Body>One mobile codebase for iPhone and Android.</Body>
      </Card>
      <Card title="Data on this phone">
        <Body>
          Teams are saved locally in this preview. Your existing app data has
          not been imported. Sign-in and cloud backup are not available yet.
        </Body>
        <Button
          title="About this build"
          onPress={() =>
            Alert.alert(
              "Migration preview",
              "This is a development build, not the replacement release. The existing iOS app remains the supported version until parity is verified.",
            )
          }
        />
      </Card>
    </>
  );
}
export default function PreviewScreen({ tab }: { tab: Destination }) {
  const paths = {
    Home: "/",
    Analysis: "/analysis",
    Matches: "/matches",
    Teams: "/teams",
    Me: "/me",
  } as const;
  return (
    <SafeAreaView edges={["top", "left", "right"]} style={s.root}>
      <View style={s.header}>
        <Text style={s.brand}>CRICK ROUTES</Text>
        <Text accessibilityRole="header" style={s.title}>
          {tab}
        </Text>
      </View>
      <ScrollView
        contentContainerStyle={s.content}
        keyboardShouldPersistTaps="handled"
      >
        <Content tab={tab} go={(d) => router.navigate(paths[d])} />
      </ScrollView>
    </SafeAreaView>
  );
}
const s = StyleSheet.create({
  root: { flex: 1, backgroundColor: c.background },
  header: { padding: 24, paddingBottom: 12 },
  brand: { color: c.accent, fontSize: 12, fontWeight: "700", letterSpacing: 2 },
  title: {
    color: c.textPrimary,
    fontSize: 28,
    fontWeight: "700",
    marginTop: 8,
  },
  content: { padding: 20, gap: 18, paddingBottom: 32 },
  hero: {
    color: c.textPrimary,
    fontSize: 32,
    fontWeight: "700",
    marginVertical: 12,
  },
  body: { color: c.textSecondary, fontSize: 17, lineHeight: 25, flexShrink: 1 },
  card: { backgroundColor: c.surface, borderRadius: 22, padding: 20, gap: 12 },
  cardTitle: { color: c.textPrimary, fontSize: 22, fontWeight: "600" },
  button: {
    backgroundColor: c.accent,
    borderRadius: 14,
    padding: 16,
    minHeight: 48,
  },
  buttonText: {
    color: c.onAccent,
    fontSize: 17,
    fontWeight: "600",
    textAlign: "center",
  },
  tabs: {
    flexDirection: "row",
    flexWrap: "wrap",
    padding: 8,
    gap: 4,
    backgroundColor: c.backgroundRaised,
  },
  tab: {
    flexGrow: 1,
    paddingVertical: 16,
    paddingHorizontal: 8,
    minHeight: 48,
    alignItems: "center",
    borderRadius: 10,
  },
  selected: { backgroundColor: c.surface },
  tabText: { color: c.textSecondary, fontSize: 13, fontWeight: "600" },
  input: {
    color: c.textPrimary,
    backgroundColor: c.backgroundRaised,
    borderRadius: 14,
    padding: 16,
    fontSize: 17,
    minHeight: 52,
  },
  row: {
    flexDirection: "row",
    alignItems: "center",
    gap: 16,
    paddingVertical: 10,
    borderBottomWidth: 1,
    borderBottomColor: c.surfaceStroke,
  },
  teamCode: { color: c.accent, fontSize: 17, fontWeight: "600" },
  error: { color: "#FFB547", fontSize: 16 },
  badge: { color: "#7FD1FF", fontSize: 13, fontWeight: "700" },
});
