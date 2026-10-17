import { useRef, useState } from "react";
import { ScrollView, Text, View } from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { router } from "expo-router";
import {
  Body,
  Button,
  Card,
  Choices,
  ErrorText,
  Field,
  IconButton,
  NumberField,
  Row,
  wholeWords,
} from "../../components/ui";
import { StripProgress } from "../../components/Strip";
import { announce } from "../../components/a11y";
import { KeyboardReveal, useKeepFocusedFieldVisible } from "../../components/keyboard";
import { useTheme } from "../../design";
import { auth } from "../../data/auth";
import { database } from "../../data/database";
import { queueMatchForSync } from "../../data/cloudSync";
import { planFirstMatch, shortNameFor, splitNames } from "./firstMatch";

const steps = ["Teams", "Match", "Players"] as const;
const formats = [
  { id: "standard", name: "Standard" },
  { id: "box", name: "Box cricket" },
  { id: "gully", name: "Gully" },
] as const;

/**
 * "Set up your first match" (cycle 2): teams, match length and optional player names in three
 * short steps, then straight to the toss. Every step has sensible defaults, so a scorer at the
 * ground can tap Next, Next, Start match. Close is always there (HIG: let people skip).
 */
export default function FirstMatchFlow() {
  const t = useTheme(),
    c = t.color;
  const [step, setStep] = useState(0),
    [teamA, setTeamA] = useState(""),
    [teamB, setTeamB] = useState(""),
    [overs, setOvers] = useState("6"),
    [players, setPlayers] = useState("6"),
    [format, setFormat] = useState<"standard" | "box" | "gully">("standard"),
    [namesA, setNamesA] = useState(""),
    [namesB, setNamesB] = useState(""),
    [error, setError] = useState(""),
    [busy, setBusy] = useState(false);
  const lock = useRef(false);
  const scroll = useRef<ScrollView>(null);
  const reveal = useKeepFocusedFieldVisible(scroll);
  const shortA = shortNameFor(teamA.trim() || "Home"),
    shortB = shortNameFor(teamB.trim() || "Away", shortA),
    n = Number(players);
  const go = (next: number) => {
    setError("");
    setStep(next);
    announce(`Step ${next + 1} of 3: ${steps[next]}`);
  };
  async function start() {
    if (lock.current) return;
    lock.current = true;
    setBusy(true);
    setError("");
    try {
      const id = `match_${Date.now()}`;
      const plan = planFirstMatch({
        id,
        date: new Date().toISOString(),
        teamNames: [teamA, teamB],
        overs: Number(overs),
        playersPerSide: n,
        format,
        playerNames: [namesA, namesB],
      });
      const db = await database(),
        book = await auth.get(),
        roster = await db.roster.get();
      await db.roster.save({
        ...roster,
        teams: [...roster.teams, ...plan.teams],
        players: [...roster.players, ...plan.players],
      });
      const match = book.currentId
        ? { ...plan.match, config: { ...plan.match.config, ownerAccountID: book.currentId } }
        : plan.match;
      await db.matches.save(match, 0);
      void queueMatchForSync(match).catch(() => {});
      router.replace({ pathname: "/matches", params: { matchId: id } });
    } catch (e) {
      setError(e instanceof Error ? e.message : "That didn't work. Nothing was saved.");
    } finally {
      lock.current = false;
      setBusy(false);
    }
  }
  return (
    <SafeAreaView edges={["top", "left", "right", "bottom"]} style={{ flex: 1, backgroundColor: c.background }}>
      <View style={{ flexDirection: "row", alignItems: "center", gap: t.space.s, padding: t.space.m, paddingBottom: t.space.xs }}>
        <View style={{ flex: 1, gap: 2 }}>
          <Text {...wholeWords} style={[t.type.callout, { color: c.textSecondary }]}>{`Step ${step + 1} of 3`}</Text>
          <Text {...wholeWords} accessibilityRole="header" style={[t.type.title, { color: c.textPrimary }]}>
            Your first match
          </Text>
        </View>
        <IconButton icon="close" label="Close" onPress={() => router.back()} />
      </View>
      <View style={{ paddingHorizontal: t.space.m }}>
        <StripProgress steps={3} current={step} label={steps[step]} />
      </View>
      <KeyboardReveal.Provider value={reveal}>
      <ScrollView
        ref={scroll}
        automaticallyAdjustKeyboardInsets
        keyboardShouldPersistTaps="handled"
        contentContainerStyle={{ padding: t.space.m, gap: t.space.m }}
      >
        {step === 0 && (
          <Card micro="Teams" title="Who's playing?">
            <Field label="First team" placeholder="Home" value={teamA} onChangeText={setTeamA} maxLength={80} autoCapitalize="words" />
            <Field label="Second team" placeholder="Away" value={teamB} onChangeText={setTeamB} maxLength={80} autoCapitalize="words" />
            <Body size="caption">{`Short names on the scoreboard: ${shortA} and ${shortB}. You can change them later in Teams.`}</Body>
          </Card>
        )}
        {step === 1 && (
          <Card micro="Match" title="How long?">
            <Choices
              label="Overs per innings"
              values={["5", "6", "10", "20"].map((id) => ({ id, name: id }))}
              selected={overs}
              onSelect={setOvers}
            />
            <NumberField label="Or type the overs" value={overs} onChangeText={setOvers} maxLength={3} />
            <Choices
              label="Players per side"
              values={["6", "8", "11"].map((id) => ({ id, name: id }))}
              selected={players}
              onSelect={setPlayers}
            />
            <NumberField label="Or type the players per side" value={players} onChangeText={setPlayers} maxLength={2} />
            <Choices label="Rules" values={formats} selected={format} onSelect={(v) => setFormat(v as typeof format)} />
            {format !== "standard" && (
              <Body size="caption">
                {format === "box"
                  ? "Box cricket: walls score runs, the roof is out, last batter can bat alone, free hit after a no-ball."
                  : "Gully: last batter can bat alone, batters retire at 25 and may come back."}
              </Body>
            )}
          </Card>
        )}
        {step === 2 && (
          <>
            <Body size="callout">
              Optional. Skip it and score now: blank names show as “{shortA} Player 1” and you can
              rename them in Teams.
            </Body>
            {[
              { name: teamA.trim() || "Home", short: shortA, value: namesA, set: setNamesA },
              { name: teamB.trim() || "Away", short: shortB, value: namesB, set: setNamesB },
            ].map((team) => (
              <Card key={team.short} micro={`${splitNames(team.value).length} of ${Number.isFinite(n) ? n : "?"} named`} title={team.name}>
                <Field
                  label={`${team.name} players, one per line, in batting order`}
                  value={team.value}
                  onChangeText={team.set}
                  multiline
                  autoCapitalize="words"
                />
              </Card>
            ))}
          </>
        )}
        <ErrorText message={error} />
      </ScrollView>
      </KeyboardReveal.Provider>
      <View
        style={{
          padding: t.space.m,
          gap: t.space.xs,
          borderTopWidth: 1,
          borderTopColor: c.stroke,
          backgroundColor: c.backgroundRaised,
        }}
      >
        {step < 2 ? (
          <Button variant="primary" title="Next" onPress={() => go(step + 1)} />
        ) : (
          <Button variant="primary" icon="play" title={busy ? "Saving…" : "Start match"} disabled={busy} onPress={() => void start()} />
        )}
        <Row stackWhenLarge style={{ justifyContent: "space-between" }}>
          {step > 0 ? (
            <Button variant="quiet" icon="chevronLeft" title="Back" onPress={() => go(step - 1)} />
          ) : (
            <View />
          )}
          {step === 1 && <Button variant="quiet" title="Skip names and start" disabled={busy} onPress={() => void start()} />}
        </Row>
      </View>
    </SafeAreaView>
  );
}
