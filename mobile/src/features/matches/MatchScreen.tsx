import { MatchRules, defaultRules } from "./MatchRules";
import { auth } from "../../data/auth";
import type { Account } from "../../data/authService";
import { canScore } from "@crick-routes/core/src/scoring/access";
import { queueMatchForSync } from "../../data/cloudSync";
import { CorrectionPanel, MatchCorrections } from "./CorrectionPanel";
import { useCallback, useRef, useState } from "react";
import {
  Alert,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  View,
} from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { router, useFocusEffect, useLocalSearchParams } from "expo-router";
import {
  record,
  replay,
  undo,
  deliveries,
  type MatchEvent,
  type Dismissal,
  type Ball,
  ScoringError,
} from "@crick-routes/core/src/scoring/match";
import { database } from "../../data/database";
import type { StoredMatch } from "../../data/matchRepository";
import type {
  ScoringPlayer,
  ScoringTeam,
} from "@crick-routes/core/src/scoring/types";
import type { Team } from "../../data/teamRepository";
import { colors as c } from "../../design/tokens";
import { createMatch, type Setup } from "./matchSetup";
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
      style={[s.button, disabled && { opacity: 0.4 }]}
    >
      <Text style={s.buttonText}>{title}</Text>
    </Pressable>
  );
}
function Field({
  label,
  value,
  set,
}: {
  label: string;
  value: string;
  set: (v: string) => void;
}) {
  return (
    <View>
      <Text style={s.text}>{label}</Text>
      <TextInput
        accessibilityLabel={label}
        value={value}
        onChangeText={set}
        style={s.input}
      />
    </View>
  );
}
function Choices({
  label,
  values,
  selected,
  onSelect,
}: {
  label: string;
  values: { id: string; name: string }[];
  selected?: string;
  onSelect: (v: string) => void;
}) {
  return (
    <View style={s.card}>
      <Text style={s.subheading}>{label}</Text>
      <View style={s.wrap}>
        {values.map((v) => (
          <Button
            key={v.id}
            title={`${selected === v.id ? "✓ " : ""}${v.name}`}
            onPress={() => onSelect(v.id)}
          />
        ))}
      </View>
    </View>
  );
}
const message = (e: unknown) =>
  e instanceof ScoringError
    ? ((
        {
          notExpected:
            "Complete the requested player selection before this action.",
          invalidBall:
            "That combination of runs, extras and dismissal is not valid.",
          playerAlreadyOut: "This player is already out.",
          bowlerCannotBowlConsecutiveOvers:
            "Choose a different bowler: consecutive overs are not allowed.",
          bowlerOverLimit: "This bowler has reached the over limit.",
          matchOver:
            "The match has ended. You can still correct earlier deliveries.",
          "invalidCorrection.noChange": "Nothing changed.",
          "invalidCorrection.overLengthChanged":
            "This edit would change a completed over’s length.",
          "invalidCorrection.newBatterNeeded":
            "Select the batter who came in after the added wicket.",
        } as Record<string, string>
      )[e.code] ?? `This action is not valid (${e.code}).`)
    : e instanceof Error
      ? e.message
      : "Unable to save. Your last accepted score is unchanged.";
export default function MatchScreen() {
  const [rules, setRules] = useState(defaultRules);
  const [account, setAccount] = useState<Account | null>(null);
  const { matchId } = useLocalSearchParams<{ matchId?: string }>();
  const [saved, setSaved] = useState<StoredMatch[]>([]),
    [teams, setTeams] = useState<ScoringTeam[]>([]),
    [rosterPlayers, setRosterPlayers] = useState<ScoringPlayer[]>([]),
    [active, setActive] = useState<StoredMatch | null>(null),
    [error, setError] = useState(""),
    [busy, setBusy] = useState(false),
    [loading, setLoading] = useState(true);
  const [a, setA] = useState(""),
    [b, setB] = useState(""),
    [overs, setOvers] = useState("6"),
    [players, setPlayers] = useState("6"),
    [format, setFormat] = useState<Setup["format"]>("standard"),
    [namesA, setNamesA] = useState(""),
    [namesB, setNamesB] = useState("");
  const lock = useRef(false);
  useFocusEffect(
    useCallback(() => {
      let live = true;
      database()
        .then(async (db) => ({
          matches: await db.matches.list(),
          roster: await db.roster.get(),
          book: await auth.get(),
        }))
        .then((data) => {
          if (live) {
            setAccount(
              data.book.accounts.find((a) => a.id === data.book.currentId) ??
                null,
            );
            setSaved(data.matches);
            if (matchId)
              setActive(
                data.matches.find((row) => row.match.config.id === matchId) ??
                  null,
              );
            setTeams(data.roster.teams);
            setRosterPlayers(data.roster.players);
          }
        })
        .catch((e) => {
          if (live) setError(message(e));
        })
        .finally(() => {
          if (live) setLoading(false);
        });
      return () => {
        live = false;
      };
    }, [matchId]),
  );
  async function save(next: StoredMatch["match"], revision: number) {
    if (lock.current) return;
    lock.current = true;
    setBusy(true);
    setError("");
    try {
      const book = await auth.get(),
        current = book.accounts.find((a) => a.id === book.currentId);
      if (!canScore(next, current))
        throw new Error(
          "Only the match owner or an assigned scorer can change this match.",
        );
      if (revision === 0 && current)
        next = {
          ...next,
          config: { ...next.config, ownerAccountID: current.id },
        };
      const db = await database();
      if ((await db.matches.get(next.config.id))?.access === "snapshot")
        throw Error(
          "This shared scorecard is read only. Request a scorer handover to edit it.",
        );
      const version = await db.matches.save(next, revision),
        value = { match: next, revision: version };
      setActive(value);
      setSaved((rows) => [
        value,
        ...rows.filter((r) => r.match.config.id !== next.config.id),
      ]);
      void queueMatchForSync(next).catch(() =>
        setError(
          "Saved on this phone. Cloud sync needs a retry from Cloud & following.",
        ),
      );
    } catch (e) {
      setError(message(e));
    } finally {
      lock.current = false;
      setBusy(false);
    }
  }
  function event(e: MatchEvent) {
    if (!active || lock.current) return;
    try {
      void save(record(active.match, e), active.revision);
    } catch (err) {
      setError(message(err));
    }
  }
  function create() {
    try {
      const selected = [
        teams.find((t) => t.id === a),
        teams.find((t) => t.id === b),
      ];
      if (selected.some((t) => !t)) throw new Error("Choose both teams first.");
      void save(
        createMatch({
          id: `match_${Date.now()}`,
          date: new Date().toISOString(),
          teams: selected as Team[],
          overs: Number(overs),
          playersPerSide: Number(players),
          format,
          ballsPerOver: Number(rules.ballsPerOver),
          wideRuns: Number(rules.wideRuns),
          noBallRuns: Number(rules.noBallRuns),
          venue: rules.venue,
          maxOversPerBowler: rules.maxOversPerBowler.trim()
            ? Number(rules.maxOversPerBowler)
            : undefined,
          houseRules: {
            ...rules.houseRules,
            retireAt: rules.retireAt.trim()
              ? Number(rules.retireAt)
              : undefined,
          },
          ...(selected.every((t) => t && t.playerIDs.length >= Number(players))
            ? {
                lineups: selected.map((t) =>
                  t!.playerIDs
                    .slice(0, Number(players))
                    .map((id) => rosterPlayers.find((p) => p.id === id)!),
                ),
              }
            : {}),
          names: [namesA.split(","), namesB.split(",")],
        }),
        0,
      );
    } catch (e) {
      setError(message(e));
    }
  }
  return (
    <SafeAreaView edges={["top", "left", "right"]} style={s.root}>
      <ScrollView
        contentContainerStyle={s.container}
        keyboardShouldPersistTaps="handled"
      >
        <Text accessibilityRole="header" style={s.heading}>
          Matches
        </Text>
        <Text style={s.muted}>Saved on this phone · optional cloud sync</Text>
        {!!error && (
          <Text accessibilityRole="alert" style={s.error}>
            {error}
          </Text>
        )}
        <Button
          title="Import shared match"
          disabled={busy}
          onPress={() => router.push("/share")}
        />
        {active ? (
          <>
            <Button
              title="All matches"
              disabled={busy}
              onPress={() => setActive(null)}
            />
            <Button
              title="Share match / PDF"
              disabled={busy}
              onPress={() =>
                router.push({
                  pathname: "/share",
                  params: { matchId: active.match.config.id },
                })
              }
            />
            {(active.access === "snapshot" ||
              !canScore(active.match, account)) && (
              <Text style={s.muted}>
                Read only · Sign in as the owner or an assigned scorer to change
                this match.
              </Text>
            )}
            <Scorer
              key={active.match.config.id}
              stored={active}
              busy={
                busy ||
                active.access === "snapshot" ||
                !canScore(active.match, account)
              }
              onEvent={event}
            />
            <Button
              title="Undo last event"
              disabled={
                busy ||
                active.access === "snapshot" ||
                !canScore(active.match, account) ||
                !active.match.events.length
              }
              onPress={() =>
                Alert.alert(
                  "Undo last event?",
                  "The previous score will be restored.",
                  [
                    { text: "Cancel", style: "cancel" },
                    {
                      text: "Undo",
                      onPress: () =>
                        void save(undo(active.match), active.revision),
                    },
                  ],
                )
              }
            />
            <Button
              title="Reload saved match"
              disabled={busy}
              onPress={() => {
                void database()
                  .then((db) => db.matches.get(active.match.config.id))
                  .then((value) => {
                    if (value) {
                      setActive(value);
                      setError("");
                    }
                  })
                  .catch((e) => setError(message(e)));
              }}
            />
          </>
        ) : (
          <>
            {loading ? (
              <Text style={s.text}>Loading matches…</Text>
            ) : (
              saved.map((row) => {
                const state = replay(row.match),
                  inn = state.innings.at(-1);
                return (
                  <Button
                    key={row.match.config.id}
                    title={`${row.match.teams.map((t) => t.shortName).join(" v ")} · ${inn ? `${inn.runs}/${inn.wickets} (${inn.oversText})` : "Not started"}`}
                    onPress={() => {
                      setActive(row);
                      setError("");
                    }}
                  />
                );
              })
            )}
            <Text style={s.subheading}>New match</Text>
            {teams.length < 2 ? (
              <Button
                title="Create two teams first"
                onPress={() => router.navigate("/teams")}
              />
            ) : (
              <>
                <Choices
                  label="First team"
                  values={teams}
                  selected={a}
                  onSelect={setA}
                />
                <Choices
                  label="Second team"
                  values={teams}
                  selected={b}
                  onSelect={setB}
                />
                <Choices
                  label="Format"
                  values={["standard", "box", "gully", "custom"].map((id) => ({
                    id,
                    name: id,
                  }))}
                  selected={format}
                  onSelect={(v) => setFormat(v as Setup["format"])}
                />
                <Field label="Overs per innings" value={overs} set={setOvers} />
                <Field
                  label="Players per side"
                  value={players}
                  set={setPlayers}
                />
                <MatchRules
                  value={rules}
                  onChange={setRules}
                  house={format === "custom"}
                />
                <Text style={s.muted}>
                  Saved rosters are used in batting order when both teams have
                  enough players. Otherwise enter names below for this match.
                </Text>
                <Field
                  label="First-team names, separated by commas (optional)"
                  value={namesA}
                  set={setNamesA}
                />
                <Field
                  label="Second-team names, separated by commas (optional)"
                  value={namesB}
                  set={setNamesB}
                />
                <Button
                  title={busy ? "Saving…" : "Create match"}
                  disabled={busy || loading}
                  onPress={create}
                />
              </>
            )}
          </>
        )}
      </ScrollView>
    </SafeAreaView>
  );
}
function Scorer({
  stored,
  busy,
  onEvent,
}: {
  stored: StoredMatch;
  busy: boolean;
  onEvent: (e: MatchEvent) => void;
}) {
  const m = stored.match,
    state = replay(m),
    inn = state.innings.at(-1);
  const name = (id: string | null) =>
    m.players.find((p) => p.id === id)?.name ?? id ?? "—";
  const [winner, setWinner] = useState(m.teams[0].id),
    [striker, setStriker] = useState(""),
    [partner, setPartner] = useState(""),
    [bowler, setBowler] = useState("");
  const [extra, setExtra] = useState("none"),
    [batRuns, setBatRuns] = useState("0"),
    [extraRuns, setExtraRuns] = useState("0"),
    [dismissal, setDismissal] = useState("none"),
    [out, setOut] = useState(""),
    [edit, setEdit] = useState<number | null>(null);
  const choose = (ids: string[]) => ids.map((id) => ({ id, name: name(id) }));
  const ball = (): MatchEvent => ({
    type: "ball",
    batRuns: Number(batRuns),
    extra: extra === "none" ? null : (extra as Ball["extra"]),
    extraRuns: Number(extraRuns),
    isBoundary: false,
    wicket:
      dismissal === "none"
        ? null
        : { kind: dismissal as Dismissal, batter: out || state.striker! },
  });
  return (
    <>
      <View style={s.card}>
        <Text style={s.subheading}>
          {m.teams.map((t) => t.name).join(" v ")}
        </Text>
        <Text style={s.score}>
          {inn ? `${inn.runs}/${inn.wickets}` : "Ready to play"}
        </Text>
        <Text style={s.text}>
          {inn ? `${inn.oversText} / ${m.config.oversPerInnings} overs` : ""}
        </Text>
        {!!state.result && <Text style={s.subheading}>{state.result}</Text>}
        <Text style={s.text}>
          Striker: {name(state.striker)} · Non-striker: {name(state.nonStriker)}
        </Text>
        <Text style={s.text}>Bowler: {name(state.bowler)}</Text>
        {state.isFreeHit && <Text style={s.error}>FREE HIT</Text>}
        {busy && (
          <Text accessibilityLiveRegion="polite" style={s.text}>
            Saving…
          </Text>
        )}
      </View>
      <MatchCorrections match={m} busy={busy} onEvent={onEvent} />
      {state.prompt === "toss" && (
        <>
          <Choices
            label="Toss winner"
            values={m.teams}
            selected={winner}
            onSelect={setWinner}
          />
          <View style={s.wrap}>
            {(["bat", "bowl"] as const).map((decision) => (
              <Button
                key={decision}
                title={`Choose to ${decision}`}
                disabled={busy}
                onPress={() => onEvent({ type: "toss", winner, decision })}
              />
            ))}
          </View>
        </>
      )}
      {state.prompt === "openers" && (
        <>
          <Choices
            label="Striker"
            values={choose(state.yetToBat)}
            selected={striker}
            onSelect={setStriker}
          />
          <Choices
            label="Non-striker"
            values={choose(state.yetToBat.filter((p) => p !== striker))}
            selected={partner}
            onSelect={setPartner}
          />
          <Choices
            label="Opening bowler"
            values={choose(state.eligibleBowlers)}
            selected={bowler}
            onSelect={setBowler}
          />
          <Button
            title="Start innings"
            disabled={
              busy ||
              !state.yetToBat.includes(striker) ||
              !state.yetToBat.includes(partner) ||
              striker === partner ||
              !state.eligibleBowlers.includes(bowler)
            }
            onPress={() => {
              const batting = m.teams.find((t) =>
                t.playerIDs.includes(striker),
              )?.id;
              if (batting)
                onEvent({
                  type: "startInnings",
                  batting,
                  striker,
                  nonStriker: partner,
                  bowler,
                });
            }}
          />
        </>
      )}
      {state.prompt === "newBatter" && (
        <Choices
          label="Next batter"
          values={choose(state.yetToBat)}
          onSelect={(player) => {
            if (!busy) onEvent({ type: "newBatter", player });
          }}
        />
      )}
      {state.prompt === "newBowler" && (
        <Choices
          label="Next bowler"
          values={choose(state.eligibleBowlers)}
          onSelect={(player) => {
            if (!busy) onEvent({ type: "newBowler", player });
          }}
        />
      )}
      {state.prompt === null && (
        <>
          <View style={s.wrap}>
            {[0, 1, 2, 3, 4, 6].map((r) => (
              <Button
                key={r}
                title={r === 0 ? "Dot" : String(r)}
                disabled={busy}
                onPress={() =>
                  onEvent({
                    type: "ball",
                    batRuns: r,
                    isBoundary: r === 4 || r === 6,
                  })
                }
              />
            ))}
          </View>
          <View style={s.wrap}>
            <Button
              title="Wide"
              disabled={busy}
              onPress={() => onEvent({ type: "ball", extra: "wide" })}
            />
            <Button
              title="No-ball"
              disabled={busy}
              onPress={() => onEvent({ type: "ball", extra: "noBall" })}
            />
            <Button
              title="Retire striker hurt"
              disabled={busy || !state.striker}
              onPress={() =>
                onEvent({ type: "retiredHurt", player: state.striker! })
              }
            />
            {(["sideWall", "backWall", "roof"] as const)
              .filter((w) => m.config.houseRules?.[w])
              .map((w) => {
                const rule = m.config.houseRules![w]!;
                return (
                  <Button
                    key={w}
                    title={
                      w === "sideWall"
                        ? "Side wall"
                        : w === "backWall"
                          ? "Back wall"
                          : "Roof"
                    }
                    disabled={busy}
                    onPress={() =>
                      onEvent({
                        type: "ball",
                        wall: w,
                        batRuns: rule.out ? 0 : (rule.runs ?? 0),
                        ...(rule.out && !state.isFreeHit
                          ? {
                              wicket: {
                                kind: "caught",
                                batter: state.striker!,
                              },
                            }
                          : {}),
                      })
                    }
                  />
                );
              })}
            <Button
              title="Swap strike"
              disabled={busy || state.lastManStanding}
              onPress={() => onEvent({ type: "swapStrike" })}
            />
          </View>
          <View style={s.card}>
            <Text style={s.subheading}>Extras or wicket</Text>
            <Field label="Runs off bat" value={batRuns} set={setBatRuns} />
            <Field
              label="Additional extras (beyond penalty)"
              value={extraRuns}
              set={setExtraRuns}
            />
            <Choices
              label="Extra"
              values={["none", "wide", "noBall", "bye", "legBye"].map((id) => ({
                id,
                name: id,
              }))}
              selected={extra}
              onSelect={setExtra}
            />
            <Choices
              label="Dismissal"
              values={[
                "none",
                "bowled",
                "caught",
                "lbw",
                "runOut",
                "stumped",
                "hitWicket",
                "retiredOut",
                "obstructingField",
              ].map((id) => ({ id, name: id }))}
              selected={dismissal}
              onSelect={setDismissal}
            />
            {dismissal !== "none" && (
              <Choices
                label="Batter out"
                values={choose(
                  [state.striker, state.nonStriker].filter(
                    (p): p is string => !!p,
                  ),
                )}
                selected={out || state.striker || ""}
                onSelect={setOut}
              />
            )}
            <Button
              title="Record delivery"
              disabled={busy}
              onPress={() => onEvent(ball())}
            />
          </View>
        </>
      )}
      {inn && !inn.isComplete && (
        <Button
          title="End innings early"
          disabled={busy}
          onPress={() =>
            Alert.alert(
              "End innings?",
              "This records an early end to the current innings.",
              [
                { text: "Cancel", style: "cancel" },
                {
                  text: "End innings",
                  onPress: () => onEvent({ type: "endInnings" }),
                },
              ],
            )
          }
        />
      )}
      {state.innings.map((i, index) => (
        <View key={index} style={s.card}>
          <Text style={s.subheading}>
            Innings {index + 1} · {i.runs}/{i.wickets}
          </Text>
          <Text style={s.text}>Batting · runs / balls</Text>
          {i.batting.map((p) => (
            <Text key={p.player} style={s.text}>
              {name(p.player)} · {p.runs}
              {!p.out ? "*" : ""} / {p.balls}{" "}
              {p.dismissal ??
                (p.retiredHurt
                  ? "retired hurt"
                  : p.retiredAtCap
                    ? "retired at cap"
                    : "")}
            </Text>
          ))}
          <Text style={s.muted}>Extras: {i.extras.total}</Text>
          <Text style={s.text}>Bowling · overs / maidens / runs / wickets</Text>
          {i.bowling.map((p) => (
            <Text key={p.player} style={s.text}>
              {name(p.player)} · {p.oversText} / {p.maidens} / {p.runs} /{" "}
              {p.wickets}
            </Text>
          ))}
        </View>
      ))}
      <View style={s.card}>
        <Text style={s.subheading}>
          Ball-by-ball · corrections & shot placement
        </Text>
        {deliveries(m).map((d) => (
          <Button
            key={d.eventIndex}
            title={`${d.innings + 1}: ${d.label} · ${name(d.striker)} · ${d.ball.batRuns ?? 0} runs${d.ball.extra ? ` + ${d.ball.extra}` : ""}${d.ball.wicket ? " · WICKET" : ""}${d.isEdited ? " · edited" : ""}`}
            disabled={busy}
            onPress={() => {
              setEdit(d.eventIndex);
            }}
          />
        ))}
        {edit !== null && (
          <CorrectionPanel
            key={`${edit}-${stored.revision}`}
            match={m}
            eventIndex={edit}
            busy={busy}
            onEvent={onEvent}
          />
        )}
      </View>
    </>
  );
}
const s = StyleSheet.create({
  root: { flex: 1, backgroundColor: c.background },
  container: { padding: 20, gap: 16, paddingBottom: 40 },
  heading: { color: c.textPrimary, fontSize: 28, fontWeight: "700" },
  subheading: { color: c.textPrimary, fontSize: 20, fontWeight: "600" },
  text: { color: c.textPrimary, fontSize: 16, lineHeight: 24 },
  muted: { color: c.textSecondary, fontSize: 14 },
  score: {
    color: c.accent,
    fontSize: 44,
    fontWeight: "700",
    fontVariant: ["tabular-nums"],
  },
  card: { padding: 18, borderRadius: 22, backgroundColor: c.surface, gap: 12 },
  wrap: { flexDirection: "row", flexWrap: "wrap", gap: 8 },
  button: {
    backgroundColor: c.accent,
    padding: 14,
    minHeight: 48,
    borderRadius: 14,
  },
  buttonText: { color: c.onAccent, fontSize: 16, fontWeight: "600" },
  input: {
    color: c.textPrimary,
    fontSize: 17,
    backgroundColor: c.backgroundRaised,
    padding: 14,
    borderRadius: 12,
    minHeight: 48,
  },
  error: { color: "#FFB547", fontSize: 16 },
});
