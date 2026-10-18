import { MatchRules, defaultRules } from "./MatchRules";
import { auth } from "../../data/auth";
import type { Account } from "../../data/authService";
import { canScore } from "@crick-routes/core/src/scoring/access";
import { queueMatchForSync } from "../../data/cloudSync";
import { MatchCorrections } from "./CorrectionPanel";
import { useCallback, useEffect, useRef, useState, type MutableRefObject, type ReactNode } from "react";
import {
  Alert,
  Animated,
  Modal,
  Pressable,
  ScrollView,
  Switch,
  Text,
  View,
} from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import { router, useFocusEffect, useLocalSearchParams } from "expo-router";
import {
  record,
  replay,
  deliveries,
  type MatchEvent,
  type Dismissal,
  type Ball,
  type Innings,
  type MatchState,
  ScoringError,
} from "@crick-routes/core/src/scoring/match";
import { database } from "../../data/database";
import type { StoredMatch } from "../../data/matchRepository";
import type { Preferences, ShotPrompt } from "../../data/preferencesRepository";
import {
  type ShotPlacement,
} from "@crick-routes/core/src/scoring/shots";

import { redoFromStack, undoWithRedo, type RedoStack } from "@crick-routes/core/src/scoring/undoHistory";
import { WagonWheel } from "../../components/WagonWheel";
import type { WheelShot } from "../../components/wagonWheelText";
import { placementWords } from "../../components/fieldGeometry";
import { Sheet } from "../../components/Sheet";
import { BallsSheet, type BallsView } from "./BallsSheet";
import { withRosterNames } from "../../data/playerNames";
import { ShotSheet } from "./ShotSheet";
import { OverCard } from "./OverCard";
import { useScoringLayout } from "./layout";
import { ShareScorecardButton } from "./ShareScorecardButton";
import { afterSheetsClose } from "./shareTiming";
import { NamePlayersCard, QuickMatchCard } from "./QuickMatch";
import { planQuickMatch, renamePlayers, unnamedPlayers } from "./quickMatchPlan";
import { usualNextBowler } from "./ballList";
import { Bails, OverIntoBook, RopeSweep, SpringIn } from "./moments";
import { setShot, shotPromptWords, shotRequestFor, wheelShots, type ShotRequest } from "./shots";
import type {
  ScoringPlayer,
  ScoringTeam,
} from "@crick-routes/core/src/scoring/types";
import type { Team } from "../../data/teamRepository";
import { createMatch, type Setup } from "./matchSetup";
import {
  Screen,
  Card,
  Body,
  Button,
  Choices,
  ErrorText,
  Field,
  NumberField,
  IconButton,
  ListRow,
  MicroLabel,
  SectionHeader,
  EmptyState,
  Row,
} from "../../components/ui";
import { BallGlyph, describeBall } from "../../components/BallGlyph";
import { Icon } from "../../components/Icon";
import { announce, spokenOvers, spokenScore } from "../../components/a11y";
import {
  fontScaleCap,
  motion,
  target,
  ThemeOverride,
  useReducedMotion,
  useTheme,
  withAlpha,
} from "../../design";
import { scoringHaptic } from "../../design/haptics";
import { feedbackFor } from "../../design/scoringFeedback";
import { dismissalWords, extraWords, formatWords, worded } from "./words";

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
            "Pick who came in next: this fix adds a wicket.",
          "invalidCorrection.invalidBall":
            "That mix of runs, extras and wicket can't happen on one ball (for example a wide that's bowled).",
          "invalidCorrection.consecutiveOvers":
            "That bowler would bowl two overs in a row. Pick someone else.",
          "invalidCorrection.overLimit": "That bowler would go over the overs limit.",
          "invalidCorrection.playerAlreadyOut": "That batter is already out at this point.",
          "invalidCorrection.playerNotBatting": "Only the two batters at the crease can face this ball.",
          "invalidCorrection.inningsWouldEnd":
            "This fix would end the innings before balls that were bowled after it.",
          "invalidCorrection.inningsWouldNotEnd":
            "This fix would leave the innings unfinished where the next one started.",
          "invalidCorrection.laterEventInvalid": "This fix doesn't fit the balls that came after it.",
          "invalidCorrection.overNotBowled": "That over hasn't been bowled.",
        } as Record<string, string>
      )[e.code] ?? `This action is not valid (${e.code}).`)
    : e instanceof Error
      ? e.message
      : "Unable to save. Your last accepted score is unchanged.";

/** What VoiceOver says after a ball: "Four. Aces 24 for 1, 3.2 overs. Free hit next." */
export function ballAnnouncement(next: StoredMatch["match"], event: MatchEvent): string {
  if (event.type !== "ball") return "";
  const state = replay(next),
    inn = state.innings.at(-1),
    team = inn ? next.teams.find((t) => t.id === inn.battingTeam)?.name ?? "" : "";
  const parts = [`${describeBall(event).label}.`];
  if (inn) parts.push(`${team} ${spokenScore(inn.runs, inn.wickets)}, ${spokenOvers(inn.oversText)}.`);
  if (state.result) parts.push(`${state.result}.`);
  else if (state.isFreeHit) parts.push("Free hit next.");
  if (state.prompt === "newBatter") parts.push("Choose the next batter.");
  if (state.prompt === "newBowler") {
    // One announcement with the end-of-over card: the over, then who bowls next by default.
    const over = inn?.overs.filter((o) => o.isComplete).at(-1),
      usual = usualNextBowler(state),
      who = usual ? next.players.find((p) => p.id === usual)?.name : null;
    const ask = who ? `${who} to bowl next, or pick another.` : "Choose the next bowler.";
    parts.push(
      over
        ? `Over ${over.number}: ${over.runs} ${over.runs === 1 ? "run" : "runs"}${over.wickets ? `, ${over.wickets} ${over.wickets === 1 ? "wicket" : "wickets"}` : ""}. ${ask}`
        : `Over complete. ${ask}`,
    );
  }
  return parts.join(" ");
}

/**
 * The last event in plain words, for the "Undone: … · Redo" bar: "Four to Kohli", "Wide",
 * "Toss", "Sam coming in". `match` still contains the event.
 */
export function eventWords(match: StoredMatch["match"], index = match.events.length - 1): string {
  const e = match.events[index];
  const name = (id: string | null | undefined) => match.players.find((p) => p.id === id)?.name ?? "player";
  if (!e) return "";
  switch (e.type) {
    case "ball": {
      const label = describeBall(e).label,
        d = deliveries(match).find((x) => x.eventIndex === index);
      if (e.wicket) return `${label}: ${name(e.wicket.batter)}`;
      // Only runs off the bat belong to a batter; extras are the bowler's or the team's.
      return d && !e.extra && (e.batRuns ?? 0) > 0 ? `${label} to ${name(d.striker)}` : label;
    }
    case "toss":
      return "Toss";
    case "startInnings":
      return "Start of innings";
    case "newBatter":
      return `${name(e.player)} coming in`;
    case "newBowler":
      return `${name(e.player)} coming on to bowl`;
    case "retiredHurt":
      return `${name(e.player)} retiring hurt`;
    case "swapStrike":
      return "Strike swap";
    case "endInnings":
      return "End of innings";
    case "correction": {
      const target =
        e.edit === "ball"
          ? deliveries({ ...match, events: match.events.slice(0, index) }).find((x) => x.eventIndex === e.target)
          : undefined;
      return target ? `Correction to ball ${target.label}` : "Correction";
    }
  }
}

const conflictMessage = /^Save conflict/;
/** How long an error or notice banner stays before it clears itself. */
export const bannerMs = 6000;
/** How long the "Undone · Redo" bar stays when nothing else happens. */
export const redoBarMs = 8000;

type Moment = { kind: "four" | "six" | "wicket"; key: number } | null;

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
    [loading, setLoading] = useState(true),
    [haptics, setHaptics] = useState(true),
    [prefs, setPrefs] = useState<Preferences | null>(null),
    [sunlightNow, setSunlightNow] = useState<boolean | null>(null),
    [moment, setMoment] = useState<Moment>(null),
    [shotMode, setShotModeState] = useState<ShotPrompt>("boundaries"),
    [shotRequest, setShotRequest] = useState<ShotRequest | null>(null),
    // Undone events (most recent last) with their words, for the "Undone · Redo" bar.
    [redo, setRedo] = useState<{ stack: RedoStack; words: string[] }>({ stack: [], words: [] });
  /** The prompt the last ball's announcement already spoke, so it isn't spoken twice. */
  const spokenPromptRef = useRef<string | null>(null);
  const clearRedo = () => setRedo((r) => (r.stack.length ? { stack: [], words: [] } : r));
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
          // Settings are optional here: scoring works with the default (haptics on).
          prefs: await Promise.resolve(db.preferences?.get()).catch(() => null),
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
            if (data.prefs) {
              setHaptics(data.prefs.haptics);
              setPrefs(data.prefs);
              setShotModeState(data.prefs.shotPlacement ?? "boundaries");
            }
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
        // Leaving the screen ends the chance to redo.
        setRedo({ stack: [], words: [] });
      };
    }, [matchId]),
  );
  /**
   * Saves the next match state. `recorded` is the event the scorer just entered: only then are
   * the result announced and the boundary/wicket haptic played (never for undo, redo or replays).
   * Resolves true only when the match was saved, so callers never confirm a failed save.
   */
  async function save(next: StoredMatch["match"], revision: number, recorded?: MatchEvent): Promise<boolean> {
    if (lock.current) return false;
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
      const request = recorded ? shotRequestFor(next, recorded, shotMode) : null;
      if (recorded) {
        // The ball's announcement already says "Choose the next batter/bowler": don't repeat it.
        spokenPromptRef.current = recorded.type === "ball" ? replay(next).prompt : null;
        setShotRequest(request);
      }
      setActive(value);
      setSaved((rows) => [
        value,
        ...rows.filter((r) => r.match.config.id !== next.config.id),
      ]);
      if (recorded) {
        scoringHaptic(recorded, haptics);
        const kind = feedbackFor(recorded);
        if (kind && recorded.type === "ball")
          setMoment({
            kind: kind === "wicket" ? "wicket" : recorded.batRuns === 6 ? "six" : "four",
            key: Date.now(),
          });
        announce(
          `${ballAnnouncement(withRosterNames(next, rosterPlayers), recorded)}${request ? " Where did it go? Pick a region, or Skip." : ""}`,
        );
      }
      void queueMatchForSync(next).catch(() =>
        setError(
          "Saved on this phone. Cloud sync needs a retry from Cloud & following.",
        ),
      );
      return true;
    } catch (e) {
      setError(message(e));
      return false;
    } finally {
      lock.current = false;
      setBusy(false);
    }
  }
  /** Records an event. Any new event skips an open "Where did it go?" sheet and clears Redo. */
  async function event(e: MatchEvent): Promise<boolean> {
    return events([e]);
  }
  /**
   * Records several events in one save (the next bowler, then the ball; a ball fix, then the
   * over's bowler). Only the last one is "recorded" for the haptic, moment and announcement.
   */
  async function events(list: MatchEvent[]): Promise<boolean> {
    if (!active || lock.current || !list.length) return false;
    setShotRequest(null);
    try {
      const next = list.reduce((m, e) => record(m, e), active.match);
      clearRedo();
      return await save(next, active.revision, list.at(-1));
    } catch (err) {
      setError(message(err));
      return false;
    }
  }
  /** Places (or clears) the shot on a ball. Never changes the score, so no haptic or moment. */
  async function placeShot(eventIndex: number, shot: ShotPlacement | null): Promise<boolean> {
    if (!active || lock.current) return false;
    const next = setShot(active.match, eventIndex, shot);
    if (!next) {
      setError("A wide or a retirement can't be placed.");
      return false;
    }
    clearRedo();
    const ok = await save(next, active.revision);
    if (ok) announce(shot ? `Placed: ${placementWords(shot)}.` : "Placement cleared.");
    return ok;
  }
  /** "Where did it go?" setting, remembered on this phone (like haptics and Sunlight). */
  function setShotMode(mode: ShotPrompt) {
    setShotModeState(mode);
    if (mode === "off") setShotRequest(null);
    if (!prefs) return;
    const next = { ...prefs, shotPlacement: mode };
    setPrefs(next);
    void database()
      .then((db) => db.preferences.save(next))
      .catch(() => setError("Shot placement changed for now but couldn't be saved."));
  }
  // Every banner clears itself (panel #2: "Nothing changed." stayed and trapped people at large
  // text). A save conflict stays a little longer, with its Reload button.
  useEffect(() => {
    if (!error) return;
    const timer = setTimeout(() => setError(""), conflictMessage.test(error) ? bannerMs * 2 : bannerMs);
    return () => clearTimeout(timer);
  }, [error]);
  // The Redo bar stays until the next action, or about 8 seconds.
  useEffect(() => {
    if (!redo.stack.length) return;
    const timer = setTimeout(() => setRedo({ stack: [], words: [] }), redoBarMs);
    return () => clearTimeout(timer);
  }, [redo]);
  /** Sunlight mode is remembered on this phone; the scoring screen opens in it next time. */
  function setSunlight(sunlight: boolean) {
    setSunlightNow(sunlight);
    if (!prefs) return;
    const next = { ...prefs, sunlight };
    setPrefs(next);
    void database()
      .then((db) => db.preferences.save(next))
      .catch(() => setError("Sunlight mode changed for now but couldn't be saved."));
  }
  /**
   * One-tap Undo (founder decision, 2026-10-13): no confirmation; the bar above the pad says
   * what went and offers Redo. No haptic. Announced only after the save succeeds.
   */
  async function undoLast(): Promise<boolean> {
    if (!active || lock.current) return false;
    const step = undoWithRedo(active.match, redo.stack);
    if (!step) return false;
    const words = eventWords(withRosterNames(active.match, rosterPlayers));
    setShotRequest(null);
    const ok = await save(step.match, active.revision);
    if (ok) {
      setRedo((r) => ({ stack: step.stack, words: [...r.words.slice(0, step.stack.length - 1), words] }));
      announce(`Undone: ${words}. Redo available.`);
    }
    return ok;
  }
  /** Re-appends the last undone event through the normal save path. No haptic, no moment. */
  async function redoLast(): Promise<boolean> {
    if (!active || lock.current) return false;
    let step;
    try {
      step = redoFromStack(active.match, redo.stack);
    } catch (e) {
      clearRedo();
      setError(message(e));
      return false;
    }
    if (!step) return false;
    const words = redo.words.at(-1) ?? "";
    const ok = await save(step.match, active.revision);
    if (ok) {
      setRedo({ stack: step.stack, words: redo.words.slice(0, -1) });
      announce(`Redone: ${words}.`);
    }
    return ok;
  }
  function reload() {
    if (!active) return;
    void database()
      .then((db) => db.matches.get(active.match.config.id))
      .then((value) => {
        if (value) {
          setActive(value);
          setError("");
          setShotRequest(null);
          clearRedo();
        }
      })
      .catch((e) => setError(message(e)));
  }
  /** Quick match: new teams and placeholder players go to the roster, then scoring starts. */
  async function quickStart(input: { teamNames: [string, string]; overs: number; playersPerSide: number }) {
    if (lock.current) return;
    try {
      const db = await database(),
        roster = await db.roster.get();
      const plan = planQuickMatch({
        id: `match_${Date.now()}`,
        date: new Date().toISOString(),
        ...input,
        roster,
      });
      if (plan.newTeams.length) {
        const next = await db.roster.save({
          ...roster,
          teams: [...roster.teams, ...plan.newTeams],
          players: [...roster.players, ...plan.newPlayers],
        });
        setTeams(next.teams);
        setRosterPlayers(next.players);
      }
      await save(plan.match, 0);
    } catch (e) {
      setError(message(e));
    }
  }
  /** "Name your players": new names go to the roster; matches show them (playerNames.ts). */
  async function renamePlaceholders(names: Record<string, string>): Promise<boolean> {
    try {
      const db = await database(),
        roster = await db.roster.get();
      const next = await db.roster.save({ ...roster, players: renamePlayers(roster.players, names) });
      setRosterPlayers(next.players);
      announce("Names saved.");
      return true;
    } catch (e) {
      setError(message(e));
      return false;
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

  if (active) {
    const readOnly = active.access === "snapshot" || !canScore(active.match, account);
    return (
      <ScoringView
        key={active.match.config.id}
        stored={{ ...active, match: withRosterNames(active.match, rosterPlayers) }}
        error={error}
        busy={busy}
        readOnly={readOnly}
        moment={moment}
        sunlight={sunlightNow ?? prefs?.sunlight ?? false}
        setSunlight={setSunlight}
        shotMode={shotMode}
        setShotMode={setShotMode}
        shotRequest={shotRequest}
        onSkipShot={() => setShotRequest(null)}
        onPlaceShot={(eventIndex, shot) => {
          setShotRequest(null);
          return placeShot(eventIndex, shot);
        }}
        undone={redo.words.at(-1) ?? null}
        redoCount={redo.stack.length}
        onRedo={() => void redoLast()}
        spokenPromptRef={spokenPromptRef}
        onEvent={event}
        onEvents={events}
        unnamed={unnamedPlayers(active.match, rosterPlayers)}
        onRenamePlayers={renamePlaceholders}
        onShareError={setError}
        onUndo={() => void undoLast()}
        onReload={reload}
        onBack={() => {
          setActive(null);
          setShotRequest(null);
          clearRedo();
          setError("");
        }}
      />
    );
  }

  return (
    <Screen
      title="Matches"
      eyebrow="Saved on this phone · optional cloud sync"
      trailing={
        <IconButton
          icon="share"
          text="Import"
          label="Import shared match"
          hint="Opens Share & import, to add a match from another phone"
          disabled={busy}
          onPress={() => router.push("/share")}
        />
      }
    >
      <ErrorText message={error} />
      {loading ? (
        <Body>Loading matches…</Body>
      ) : saved.length ? (
        <View style={{ gap: 8 }}>
          {saved.map((row) => (
            <MatchRow
              key={row.match.config.id}
              row={row}
              onPress={() => {
                setActive(row);
                setError("");
              }}
            />
          ))}
        </View>
      ) : (
        <EmptyState
          art="scorebook"
          title="No matches yet. Toss up?"
          message="Type two team names below and start scoring; name the players after. Everything stays on this phone."
        />
      )}
      <SectionHeader title="New match" />
      <QuickMatchCard
        teams={teams}
        busy={busy || loading}
        onStart={(input) => void quickStart(input)}
        onGuided={() => router.push("/first-match")}
      />
      {teams.length >= 2 && (
        <>
          <SectionHeader title="Full setup: rules, rosters, format" />
          <Card micro="Teams">
            <Choices label="First team" values={teams} selected={a} onSelect={setA} />
            <Choices label="Second team" values={teams} selected={b} onSelect={setB} />
          </Card>
          <Card>
            <Choices
              label="Format"
              values={worded(["standard", "box", "gully", "custom"], formatWords)}
              selected={format}
              onSelect={(v) => setFormat(v as Setup["format"])}
            />
            <Row gap={12} style={{ alignItems: "flex-start" }}>
              <View style={{ flex: 1, minWidth: 140 }}>
                <NumberField label="Overs per innings" value={overs} onChangeText={setOvers} />
              </View>
              <View style={{ flex: 1, minWidth: 140 }}>
                <NumberField label="Players per side" value={players} onChangeText={setPlayers} />
              </View>
            </Row>
          </Card>
          <Card micro="Rules">
            <MatchRules value={rules} onChange={setRules} house={format === "custom"} />
          </Card>
          <Card micro="Players">
            <Body size="callout">
              Saved rosters are used in batting order when both teams have
              enough players. Otherwise enter names below for this match.
            </Body>
            <Field
              label="First-team names, separated by commas (optional)"
              value={namesA}
              onChangeText={setNamesA}
            />
            <Field
              label="Second-team names, separated by commas (optional)"
              value={namesB}
              onChangeText={setNamesB}
            />
          </Card>
          <Button
            variant="primary"
            icon="plus"
            title={busy ? "Saving…" : "Create match"}
            disabled={busy || loading}
            onPress={create}
          />
        </>
      )}
    </Screen>
  );
}


function MatchRow({ row, onPress }: { row: StoredMatch; onPress: () => void }) {
  const t = useTheme();
  const state = replay(row.match),
    inn = state.innings.at(-1),
    title = row.match.teams.map((x) => x.name).join(" v "),
    date = new Date(row.match.config.date).toLocaleDateString(undefined, {
      day: "numeric",
      month: "short",
    });
  const score = inn ? `${inn.runs}/${inn.wickets} (${inn.oversText})` : "Not started";
  const spoken = inn
    ? `${spokenScore(inn.runs, inn.wickets)} after ${spokenOvers(inn.oversText)}`
    : "not started";
  // At large text the score moves under the names, so the team names are never squeezed out
  // (panel #4: Sam saw only "10/1 (1.0").
  const { compact } = useScoringLayout();
  return (
    <ListRow
      icon={state.result ? "flag" : "ball"}
      iconColor={state.result ? t.color.textSecondary : t.color.wicket}
      title={title}
      caption={compact ? `${score} · ${date} · ${state.result ?? "Unfinished"}` : `${date} · ${state.result ?? "Unfinished"}`}
      accessibilityLabel={`${title}, ${spoken}, ${state.result ?? "unfinished"}`}
      trailing={
        compact ? undefined : <Text style={[t.type.number, { color: t.color.textPrimary }]}>{score}</Text>
      }
      onPress={onPress}
    />
  );
}

/** The live scoring screen: score header and context scroll, the keypad stays at the bottom. */
function ScoringView(props: {
  stored: StoredMatch;
  error: string;
  busy: boolean;
  readOnly: boolean;
  moment: Moment;
  /** Resolves true once the event is saved (the delivery sheet stays open until then). */
  onEvent: (e: MatchEvent) => Promise<boolean>;
  onEvents: (list: MatchEvent[]) => Promise<boolean>;
  /** Roster players in this match still called by a placeholder name. */
  unnamed: ScoringPlayer[];
  onRenamePlayers: (names: Record<string, string>) => Promise<boolean>;
  onShareError: (message: string) => void;
  onUndo: () => void;
  onReload: () => void;
  onBack: () => void;
  sunlight: boolean;
  setSunlight: (v: boolean) => void;
  shotMode: ShotPrompt;
  setShotMode: (mode: ShotPrompt) => void;
  shotRequest: ShotRequest | null;
  onSkipShot: () => void;
  onPlaceShot: (eventIndex: number, shot: ShotPlacement | null) => Promise<boolean>;
  /** Words for the most recent undone event ("Four to Kohli"), while Redo is possible. */
  undone: string | null;
  redoCount: number;
  onRedo: () => void;
  spokenPromptRef: MutableRefObject<string | null>;
}) {
  return (
    <ThemeOverride palette={props.sunlight ? "sunlight" : null}>
      <ScoringBody {...props} />
    </ThemeOverride>
  );
}

function ScoringBody({
  stored,
  error,
  busy: saving,
  readOnly,
  moment,
  onEvent,
  onEvents,
  unnamed,
  onRenamePlayers,
  onShareError,
  onUndo,
  onReload,
  onBack,
  sunlight,
  setSunlight,
  shotMode,
  setShotMode,
  shotRequest,
  onSkipShot,
  onPlaceShot,
  undone,
  redoCount,
  onRedo,
  spokenPromptRef,
}: Parameters<typeof ScoringView>[0]) {
  const t = useTheme(),
    c = t.color;
  const m = stored.match,
    state = replay(m),
    inn = state.innings.at(-1),
    busy = saving || readOnly;
  const name = (id: string | null) =>
    m.players.find((p) => p.id === id)?.name ?? id ?? "—";
  const hand = (id: string | null) => m.players.find((p) => p.id === id)?.battingHand ?? null;
  const [sheet, setSheet] = useState<SheetMode | null>(null),
    [actions, setActions] = useState(false),
    [balls, setBalls] = useState<BallsView | null>(null),
    [unlocked, setUnlocked] = useState(false),
    [wheelFor, setWheelFor] = useState<string | null>(null);
  const live = state.prompt === null && !!inn && !inn.isComplete;
  // End of an over: the check card shows above the pad and the pad stays live; the next ball
  // brings on the selected bowler first.
  const overBreak = state.prompt === "newBowler" && !!inn && !inn.isComplete;
  const finishedOver = overBreak ? inn!.overs.filter((o) => o.isComplete).at(-1) : undefined;
  const breakKey = finishedOver ? `${state.innings.length}-${finishedOver.number}` : "";
  const [picked, setPicked] = useState<{ key: string; id: string } | null>(null);
  const nextBowler = overBreak
    ? picked?.key === breakKey && state.eligibleBowlers.includes(picked.id)
      ? picked.id
      : usualNextBowler(state)
    : null;
  /** A ball from the pad or the delivery sheet; at an over break, the next bowler comes on first. */
  const sendBall = (e: MatchEvent): Promise<boolean> =>
    overBreak && nextBowler ? onEvents([{ type: "newBowler", player: nextBowler }, e]) : onEvent(e);
  const shots = wheelShots(m);
  /** Opens one ball in the ball list sheet (from the ball list, the scorecard wheel). */
  const openBall = (eventIndex: number) => {
    const d = deliveries(m).find((x) => x.eventIndex === eventIndex);
    if (d) setBalls({ innings: d.innings, over: d.over, edit: eventIndex });
  };
  /** Opens the ball list at an innings (and an over), e.g. from the score header. */
  const openBalls = (over: number | null = null) =>
    setBalls({ innings: Math.max(0, state.innings.length - 1), over, edit: null });
  /** Fire and forget: key handlers must not hand the save's promise back to the press. */
  const fire = (e: MatchEvent) => {
    void onEvent(e);
  };
  useEffect(() => {
    // A prompt that the last ball's announcement already spoke isn't spoken again: on iOS a new
    // announcement cuts off the one being read, and the scorer would lose the score.
    if (state.prompt && spokenPromptRef.current === state.prompt) {
      spokenPromptRef.current = null;
      return;
    }
    spokenPromptRef.current = null;
    if (state.prompt === "newBatter") announce("Choose the next batter.");
    if (state.prompt === "newBowler") announce("Choose the next bowler.");
  }, [state.prompt, spokenPromptRef]);
  const asking =
    !readOnly && shotRequest && shotRequest.eventIndex === m.events.length - 1 ? shotRequest : null;
  const wheelLine = wheelFor && inn ? inn.batting.find((b) => b.player === wheelFor) : undefined;
  // Large text or a small phone (panel #3): a pinned one-line score, a tight pad, and a
  // full-screen shot sheet.
  const { compact } = useScoringLayout();
  const [expanded, setExpanded] = useState(false);
  const canBowl = live || (overBreak && !!nextBowler);
  // After a wicket the pad stays where it is (Undo in the same place, panel #9); the scoring
  // keys wait until the next batter is in.
  const waiting = !canBowl && !!inn && !inn.isComplete && state.prompt === "newBatter";
  const shotSheet = asking && (
    <ShotSheet
      key={asking.eventIndex}
      request={asking}
      batterName={name(asking.batter)}
      hand={hand(asking.batter)}
      mode={shotMode}
      fullScreen={compact}
      onSkip={onSkipShot}
      onPlace={(shot) => void onPlaceShot(asking.eventIndex, shot)}
    />
  );
  return (
    <SafeAreaView edges={["top", "left", "right", "bottom"]} style={{ flex: 1, backgroundColor: c.background }}>
      <View
        style={{
          flexDirection: "row",
          alignItems: "center",
          gap: t.space.xs,
          paddingHorizontal: t.space.m,
          paddingVertical: t.space.xs,
        }}
      >
        <IconButton icon="chevronLeft" label="All matches" disabled={saving} onPress={onBack} />
        <Text
          accessibilityRole="header"
          numberOfLines={2}
          style={[t.type.headline, { color: c.textPrimary, flex: 1, textAlign: "center" }]}
        >
          {m.teams.map((x) => x.name).join(" v ")}
        </Text>
        <IconButton
          icon="more"
          text="More"
          label="More actions"
          hint="Sunlight mode, share, reload and other match actions"
          onPress={() => setActions(true)}
        />
      </View>
      {compact && !!inn && (
        <CompactScore
          stored={stored}
          state={state}
          inn={inn}
          expanded={expanded}
          onToggle={() => setExpanded(!expanded)}
        />
      )}
      <View style={{ flex: 1 }}>
        <ScrollView
          style={{ flex: 1 }}
          contentContainerStyle={{ padding: t.space.m, paddingTop: t.space.xs, gap: t.space.m }}
          keyboardShouldPersistTaps="handled"
        >
          {readOnly && (
            <Body size="callout">
              Read only · Sign in as the owner or an assigned scorer to change this match.
            </Body>
          )}
          {compact && inn && !expanded ? null : inn ? (
            <ScoreHeader
              stored={stored}
              state={state}
              inn={inn}
              moment={moment}
              onBatter={(player) => setWheelFor(player)}
              onOpenBalls={() => openBalls()}
            />
          ) : (
            <Card micro={formatWords[m.config.format ?? "standard"]} title="Ready to play">
              <Body>Toss first, then pick the openers.</Body>
            </Card>
          )}
          {!!state.result && (
            <Card micro="Result" title={state.result}>
              <ShareScorecardButton match={m} primary onError={onShareError} />
              <Body>You can still correct earlier deliveries below.</Body>
            </Card>
          )}
          {!!state.result && <NamePlayersCard match={m} unnamed={unnamed} busy={saving} onSave={onRenamePlayers} />}
          {saving && (
            <Text accessibilityLiveRegion="polite" style={[t.type.caption, { color: c.textSecondary }]}>
              Saving…
            </Text>
          )}
          {!overBreak && <Prompts state={state} stored={stored} busy={busy} name={name} onEvent={fire} />}
          {inn && <Pulse key={state.innings.length} inn={inn} />}
          <MatchCorrections match={m} busy={busy} onEvent={fire} />
          {state.innings.length > 0 && !state.result && <ShareScorecardButton match={m} onError={onShareError} />}
          {state.innings.map((i, index) => (
            <Scorecard
              key={index}
              inn={i}
              index={index}
              name={name}
              hand={hand}
              teams={m.teams}
              shots={shots.filter((s) => s.innings === index)}
              onOpenBall={busy ? undefined : openBall}
            />
          ))}
          <Card title="Ball by ball" micro="Tap a ball to place the shot or correct it">
            {deliveries(m).length ? (
              [...deliveries(m)].reverse().map((d) => (
                <ListRow
                  key={d.eventIndex}
                  leading={<BallGlyph ball={d.ball} edited={d.isEdited} size={28} />}
                  title={`${d.innings + 1} · ${d.label} · ${name(d.striker)}`}
                  caption={`${describeBall(d.ball, d.isEdited).label}${d.bowler ? ` · ${name(d.bowler)} bowling` : ""}${d.ball.shot ? ` · ${placementWords(d.ball.shot as ShotPlacement)}` : ""}`}
                  disabled={busy}
                  onPress={() => openBall(d.eventIndex)}
                />
              ))
            ) : (
              <Body size="callout">No balls bowled yet.</Body>
            )}
          </Card>
        </ScrollView>
        {!!shotSheet && !compact && (
          <View style={{ position: "absolute", left: 0, right: 0, bottom: 0 }}>{shotSheet}</View>
        )}
      </View>
      {compact && (
        // At large text the sheet needs the whole screen (Sam couldn't place a four in a strip).
        <Modal visible={!!shotSheet} animationType="slide" presentationStyle="fullScreen" onRequestClose={onSkipShot}>
          {shotSheet}
        </Modal>
      )}
      <View
        style={{
          paddingHorizontal: t.space.m,
          paddingTop: t.space.xs,
          paddingBottom: t.space.xs,
          gap: t.space.xs,
          backgroundColor: c.backgroundRaised,
          borderTopWidth: sunlight ? 2 : 1,
          borderTopColor: c.stroke,
        }}
      >
        <ErrorText message={error} />
        {conflictMessage.test(error) && (
          <Button title="Reload match" icon="reload" disabled={saving} onPress={onReload} />
        )}
        {!!undone && !readOnly && <RedoBar words={undone} count={redoCount} disabled={saving} onRedo={onRedo} />}
        {overBreak && !!finishedOver && !readOnly && (
          <OverCard
            key={breakKey}
            over={finishedOver}
            bowlerName={name(finishedOver.bowler)}
            figures={inn!.bowling.find((b) => b.player === finishedOver.bowler)}
            eligible={state.eligibleBowlers}
            selected={nextBowler}
            name={name}
            busy={saving}
            onSelect={(id) => setPicked({ key: breakKey, id })}
            onLooksRight={() => nextBowler && fire({ type: "newBowler", player: nextBowler })}
            onFix={() => openBalls(finishedOver.number)}
            compact={compact}
          />
        )}
        {(canBowl || waiting) && (
          <Keypad
            match={m}
            state={state}
            busy={busy}
            readOnly={readOnly}
            waiting={waiting}
            compact={compact}
            canUndo={!readOnly && m.events.length > 0}
            onEvent={(e) => void sendBall(e)}
            onUndo={onUndo}
            onSheet={setSheet}
          />
        )}
        {!canBowl && !waiting && m.events.length > 0 && (
          <Button
            title="Undo last event"
            icon="undo"
            disabled={readOnly}
            onPress={onUndo}
          />
        )}
      </View>
      <DeliverySheet
        key={sheet ?? "closed"}
        mode={sheet}
        state={state}
        name={name}
        busy={busy}
        error={error}
        onClose={() => setSheet(null)}
        onRecord={async (e) => {
          // The sheet stays open until the save succeeds, so a failure never loses the input.
          if (await sendBall(e)) setSheet(null);
        }}
      />
      <BallsSheet
        view={balls}
        setView={setBalls}
        match={m}
        state={state}
        name={name}
        hand={hand}
        busy={busy}
        revision={stored.revision}
        unlocked={unlocked}
        onUnlock={() => setUnlocked(true)}
        onEvent={fire}
        onEvents={onEvents}
        onPlaceShot={onPlaceShot}
        error={error}
      />
      <Sheet
        visible={!!wheelFor}
        title={wheelFor ? `${name(wheelFor)}${wheelLine ? ` · ${wheelLine.runs} (${wheelLine.balls})` : ""}` : "Wagon wheel"}
        onClose={() => setWheelFor(null)}
      >
        {!!wheelFor && (
          <WagonWheel
            title={name(wheelFor)}
            hand={hand(wheelFor)}
            shots={shots.filter((s) => s.batter === wheelFor && s.innings === state.innings.length - 1)}
            describe={(s) => (s.bowler ? `Off ${name(s.bowler)}` : "")}
          />
        )}
      </Sheet>
      <ActionsSheet
        visible={actions}
        onClose={() => setActions(false)}
        sunlight={sunlight}
        setSunlight={setSunlight}
        shotMode={shotMode}
        setShotMode={setShotMode}
        items={[
          {
            title: "Swap strike",
            icon: "swap",
            disabled: busy || !live || state.lastManStanding,
            onPress: () => void onEvent({ type: "swapStrike" }),
          },
          {
            title: "Retire striker hurt",
            icon: "close",
            disabled: busy || !live || !state.striker,
            onPress: () => void onEvent({ type: "retiredHurt", player: state.striker! }),
          },
          {
            title: "Share match / PDF",
            icon: "share",
            disabled: saving,
            // Wait for this menu to finish closing, or iOS drops the next sheet (panel #5).
            onPress: () =>
              void afterSheetsClose().then(() => router.push({ pathname: "/share", params: { matchId: m.config.id } })),
          },
          {
            title: "Reload saved match",
            icon: "reload",
            disabled: saving,
            onPress: onReload,
          },
          {
            title: "End innings early",
            icon: "flag",
            destructive: true,
            disabled: busy || !inn || inn.isComplete,
            onPress: () =>
              Alert.alert(
                "End innings?",
                "This records an early end to the current innings. You can undo it.",
                [
                  { text: "Cancel", style: "cancel" },
                  {
                    text: "End innings",
                    style: "destructive",
                    onPress: () => void onEvent({ type: "endInnings" }),
                  },
                ],
              ),
          },
        ]}
      />
    </SafeAreaView>
  );
}

/** "Undone: Four to Kohli · Redo": one-tap Undo's safety net, above the pad. */
function RedoBar({
  words,
  count,
  disabled,
  onRedo,
}: {
  words: string;
  count: number;
  disabled: boolean;
  onRedo: () => void;
}) {
  const t = useTheme(),
    c = t.color;
  return (
    <View
      testID="redoBar"
      style={{
        flexDirection: "row",
        alignItems: "center",
        gap: t.space.s,
        minHeight: target.min,
        paddingLeft: t.space.s,
        borderRadius: t.radius.control,
        backgroundColor: c.surfaceHigh,
        borderWidth: t.name === "sunlight" ? 2 : 1,
        borderColor: c.strokeStrong,
      }}
    >
      <Icon name="undo" size={18} color={c.textSecondary} />
      <Text style={[t.type.callout, { color: c.textPrimary, flex: 1 }]}>
        {`Undone: ${words}${count > 1 ? ` (+${count - 1} more)` : ""}`}
      </Text>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={`Redo ${words}`}
        accessibilityHint={count > 1 ? `${count} events can be redone, newest first` : undefined}
        disabled={disabled}
        onPress={onRedo}
        // A real button (panel #9: it was a small underlined word): outlined, full height, icon.
        style={({ pressed }) => ({
          minHeight: target.min - 8,
          minWidth: 88,
          margin: 4,
          paddingHorizontal: t.space.m,
          flexDirection: "row",
          gap: 6,
          alignItems: "center",
          justifyContent: "center",
          borderRadius: t.radius.control,
          backgroundColor: pressed ? c.surface : c.backgroundRaised,
          borderWidth: t.name === "sunlight" ? 2 : 1.5,
          borderColor: c.textPrimary,
          opacity: disabled ? 0.45 : 1,
        })}
      >
        <View style={{ transform: [{ scaleX: -1 }] }}>
          <Icon name="undo" size={18} color={c.textPrimary} />
        </View>
        <Text style={[t.type.headline, { color: c.textPrimary }]}>Redo</Text>
      </Pressable>
    </View>
  );
}

/**
 * Large text (panel #3): the score as one pinned line that never scrolls away, "124/3 (15.2) ·
 * Kohli* 48 (31)". Tap it to show the full score card below.
 */
function CompactScore({
  stored,
  state,
  inn,
  expanded,
  onToggle,
}: {
  stored: StoredMatch;
  state: MatchState;
  inn: Innings;
  expanded: boolean;
  onToggle: () => void;
}) {
  const t = useTheme(),
    c = t.color;
  const m = stored.match,
    team = m.teams.find((x) => x.id === inn.battingTeam),
    striker = state.striker ? m.players.find((p) => p.id === state.striker)?.name : undefined,
    line = state.striker ? inn.batting.find((b) => b.player === state.striker) : undefined,
    bpo = m.config.ballsPerOver ?? 6,
    chase =
      inn.target !== null && inn.runsNeeded !== null
        ? `need ${inn.runsNeeded} from ${Math.max(0, m.config.oversPerInnings * bpo - inn.legalBalls)}`
        : null;
  const text = `${team?.shortName ?? ""} ${inn.runs}/${inn.wickets} (${inn.oversText})${striker ? ` · ${striker}* ${line?.runs ?? 0} (${line?.balls ?? 0})` : ""}${chase ? ` · ${chase}` : ""}`;
  return (
    <Pressable
      testID="scoring.compactScore"
      accessibilityRole="button"
      accessibilityLabel={`${team?.name ?? ""} ${spokenScore(inn.runs, inn.wickets)}, ${spokenOvers(inn.oversText)}${striker ? `, ${striker} on strike, ${line?.runs ?? 0} off ${line?.balls ?? 0} balls` : ""}${chase ? `, ${chase} balls` : ""}`}
      accessibilityHint={expanded ? "Hides the full score card" : "Shows the full score card"}
      accessibilityState={{ expanded }}
      onPress={onToggle}
      style={({ pressed }) => ({
        flexDirection: "row",
        alignItems: "center",
        gap: t.space.xs,
        minHeight: target.min,
        marginHorizontal: t.space.m,
        marginBottom: t.space.xs,
        paddingHorizontal: t.space.s,
        borderRadius: t.radius.control,
        backgroundColor: pressed ? c.surfaceHigh : c.surface,
        borderWidth: t.name === "sunlight" ? 2 : 1,
        borderColor: c.strokeStrong,
      })}
    >
      <Text numberOfLines={2} style={[t.type.headline, { color: c.textPrimary, flex: 1, fontVariant: ["tabular-nums"] }]}>
        {text}
      </Text>
      <Text style={[t.type.caption, { color: c.textSecondary, fontWeight: "700" }]}>{expanded ? "Less" : "More"}</Text>
    </Pressable>
  );
}

/** Score, overs, run rate, chase, batters, bowler and this over, in one card. */
function ScoreHeader({
  stored,
  state,
  inn,
  moment,
  onBatter,
  onOpenBalls,
}: {
  stored: StoredMatch;
  state: MatchState;
  inn: Innings;
  moment: Moment;
  /** Opens that batter's wagon wheel. */
  onBatter: (player: string) => void;
  /** Tap the score: the ball list, for one-tap fixes. */
  onOpenBalls: () => void;
}) {
  const t = useTheme(),
    c = t.color,
    reduced = useReducedMotion();
  const [size, setSize] = useState({ width: 0, height: 0 });
  const m = stored.match,
    team = m.teams.find((x) => x.id === inn.battingTeam),
    bpo = m.config.ballsPerOver ?? 6,
    name = (id: string | null) => m.players.find((p) => p.id === id)?.name ?? "—";
  const [flash] = useState(() => new Animated.Value(0)),
    [roll] = useState(() => new Animated.Value(0));
  // The FOUR / SIX / WICKET word replaces the run rate for 1.4 s after the ball.
  const [expired, setExpired] = useState<number | null>(null);
  const callout =
    moment && expired !== moment.key
      ? moment.kind === "wicket"
        ? "WICKET"
        : moment.kind === "six"
          ? "SIX"
          : "FOUR"
      : null;
  useEffect(() => {
    if (!moment) return;
    const up = reduced ? motion.reduced : 60,
      down = reduced ? motion.reduced : 640;
    Animated.sequence([
      Animated.timing(flash, { toValue: 1, duration: up, useNativeDriver: true }),
      Animated.timing(flash, { toValue: 0, duration: down, useNativeDriver: true }),
    ]).start();
    // With Reduce Motion, WICKET stays until the next ball (UI_DIRECTION 3, moment 2).
    if (reduced && moment.kind === "wicket") return;
    const timer = setTimeout(() => setExpired(moment.key), 1400);
    return () => clearTimeout(timer);
  }, [moment, flash, reduced]);
  // Moment 3: when a finished over leaves "this over", its glyphs slide into the book.
  const [leaving, setLeaving] = useState<{ balls: Ball[]; key: string } | null>(null);
  const shownOver = useRef<{ key: string; balls: Ball[]; complete: boolean } | null>(null);
  // Score digits roll up when the total changes (a fade with Reduce Motion).
  useEffect(() => {
    roll.setValue(1);
    Animated.timing(roll, {
      toValue: 0,
      duration: reduced ? motion.reduced : motion.select,
      useNativeDriver: true,
    }).start();
  }, [inn.runs, inn.wickets, roll, reduced]);
  const tint = moment?.kind === "wicket" ? c.wicket : c.boundary;
  const over = inn.overs.filter((o) => o.balls.length).at(-1),
    current = over && !(over.isComplete && state.prompt === null) ? over : undefined,
    slots = current && !current.isComplete ? Math.max(0, bpo - current.legalBalls) : 0;
  const overKey = current ? `${state.innings.length}-${current.number}` : "none";
  useEffect(() => {
    const was = shownOver.current;
    if (was?.complete && was.key !== overKey) setLeaving({ balls: was.balls, key: was.key });
    shownOver.current = current ? { key: overKey, balls: current.balls, complete: current.isComplete } : null;
  }, [overKey, current]);
  const endLeaving = useCallback(() => setLeaving(null), []);
  const striker = state.striker ? inn.batting.find((b) => b.player === state.striker) : undefined,
    partner = state.nonStriker ? inn.batting.find((b) => b.player === state.nonStriker) : undefined,
    bowler = state.bowler ? inn.bowling.find((b) => b.player === state.bowler) : undefined;
  const chase =
    inn.target !== null && inn.runsNeeded !== null
      ? `Need ${inn.runsNeeded} from ${Math.max(0, m.config.oversPerInnings * bpo - inn.legalBalls)} balls`
      : null;
  const spoken = `${team?.name ?? ""} ${spokenScore(inn.runs, inn.wickets)}, ${spokenOvers(inn.oversText)}${chase ? `, ${chase.toLowerCase()}` : ""}`;
  return (
    <View
      onLayout={(e) => {
        const { width, height } = e.nativeEvent.layout;
        if (width !== size.width || height !== size.height) setSize({ width, height });
      }}
      style={{
        padding: t.space.m,
        gap: t.space.s,
        borderRadius: t.radius.card,
        borderCurve: "continuous",
        backgroundColor: c.surface,
        borderWidth: t.name === "sunlight" ? 2 : 1,
        borderColor: c.stroke,
        overflow: "hidden",
      }}
    >
      {!!moment && moment.kind !== "wicket" && expired !== moment.key && (
        <RopeSweep key={moment.key} width={size.width} height={size.height} six={moment.kind === "six"} reduced={reduced} />
      )}
      <Animated.View
        pointerEvents="none"
        style={{
          position: "absolute",
          left: 0,
          right: 0,
          top: 0,
          bottom: 0,
          borderRadius: t.radius.card,
          borderWidth: 3,
          borderColor: tint,
          backgroundColor: withAlpha(tint, 0.14),
          opacity: flash,
        }}
      />
      <View style={{ flexDirection: "row", alignItems: "flex-start", gap: t.space.s }}>
        <Pressable
          accessible
          accessibilityRole="button"
          accessibilityLabel={spoken}
          accessibilityHint="Opens the innings ball by ball, to fix any ball"
          testID="scoring.score"
          onPress={onOpenBalls}
          style={({ pressed }) => ({ flex: 1, gap: 2, opacity: pressed ? 0.75 : 1 })}
        >
          <Row gap={6}>
            {!!team?.colorHex && (
              <View style={{ width: 10, height: 10, borderRadius: 3, backgroundColor: team.colorHex }} />
            )}
            <MicroLabel>
              {`${team?.shortName ?? ""} · Innings ${state.innings.length} · ${formatWords[m.config.format ?? "standard"]}`}
            </MicroLabel>
          </Row>
          <View style={{ flexDirection: "row", alignItems: "baseline", gap: t.space.xs, flexWrap: "wrap" }}>
            <Animated.Text
              maxFontSizeMultiplier={fontScaleCap.score}
              style={[
                t.type.score,
                {
                  color: c.textPrimary,
                  opacity: roll.interpolate({ inputRange: [0, 1], outputRange: [1, 0.2] }),
                  transform: [
                    { translateY: roll.interpolate({ inputRange: [0, 1], outputRange: [0, reduced ? 0 : 12] }) },
                  ],
                },
              ]}
            >
              {`${inn.runs}/${inn.wickets}`}
            </Animated.Text>
            <Text maxFontSizeMultiplier={1.4} style={[t.type.number, { color: c.textSecondary }]}>
              ({inn.oversText})
            </Text>
          </View>
        </Pressable>
        <View style={{ alignItems: "flex-end", gap: 2, minWidth: 64 }}>
          {callout ? (
            <View style={{ flexDirection: "row", alignItems: "flex-end", gap: t.space.xs }}>
              {callout === "WICKET" && <Bails key={moment?.key} reduced={reduced} />}
              <Text
                accessibilityElementsHidden
                importantForAccessibility="no"
                style={[t.type.title2, { color: callout === "WICKET" ? c.wicket : c.boundary, fontWeight: "800" }]}
              >
                {callout}
              </Text>
            </View>
          ) : (
            <View accessible accessibilityLabel={`Run rate ${inn.runRate?.toFixed(2) ?? "not yet"}`} style={{ alignItems: "flex-end" }}>
              <Text style={[t.type.number, { color: c.textPrimary }]}>
                {inn.runRate !== null ? inn.runRate.toFixed(2) : "–"}
              </Text>
              <MicroLabel>CRR</MicroLabel>
            </View>
          )}
        </View>
      </View>
      {!!chase && (
        <Row style={{ justifyContent: "space-between" }}>
          <Text style={[t.type.caption, { color: c.textSecondary }]}>Target {inn.target}</Text>
          <Text style={[t.type.caption, { color: c.textPrimary, fontWeight: "700" }]}>{chase}</Text>
          {inn.requiredRunRate !== null && (
            <Text style={[t.type.caption, { color: c.textSecondary }]}>
              RRR {inn.requiredRunRate.toFixed(2)}
            </Text>
          )}
        </Row>
      )}
      <View style={{ height: 1, backgroundColor: c.stroke }} />
      <Row gap={t.space.s} style={{ alignItems: "flex-start" }}>
        <BatterLine
          label={name(state.striker)}
          line={striker}
          onStrike
          empty={!state.striker}
          onPress={state.striker ? () => onBatter(state.striker!) : undefined}
        />
        {state.lastManStanding ? (
          <Text style={[t.type.caption, { color: c.warning, fontWeight: "700", flex: 1 }]}>
            Last man standing
          </Text>
        ) : (
          <BatterLine
            label={name(state.nonStriker)}
            line={partner}
            onStrike={false}
            empty={!state.nonStriker}
            onPress={state.nonStriker ? () => onBatter(state.nonStriker!) : undefined}
          />
        )}
      </Row>
      <View
        accessible
        accessibilityLabel={
          bowler
            ? `${name(state.bowler)} bowling, ${bowler.oversText} overs, ${bowler.maidens} maidens, ${bowler.runs} runs, ${bowler.wickets} wickets`
            : "Next bowler"
        }
        style={{ flexDirection: "row", alignItems: "center", gap: t.space.xs }}
      >
        <Icon name="ball" size={16} color={c.textTertiary} />
        <Text numberOfLines={1} style={[t.type.callout, { color: c.textSecondary, flex: 1 }]}>
          {state.bowler ? name(state.bowler) : "Next bowler"}
        </Text>
        {!!bowler && (
          <Text style={[t.type.number, { fontSize: 15, color: c.textPrimary }]}>
            {bowler.oversText}-{bowler.maidens}-{bowler.runs}-{bowler.wickets}
          </Text>
        )}
      </View>
      <View style={{ flexDirection: "row", alignItems: "center", gap: t.space.xs, flexWrap: "wrap" }}>
        <View style={{ minWidth: 72, gap: 2 }}>
          <MicroLabel>{current?.isComplete ? `Over ${current.number}` : "This over"}</MicroLabel>
          {state.isFreeHit && (
            <Text
              accessibilityLabel="Free hit: only a run out counts"
              style={[t.type.micro, { color: c.warning, fontWeight: "800" }]}
            >
              FREE HIT
            </Text>
          )}
        </View>
        <Row gap={6} style={{ flex: 1 }}>
          {!!leaving && <OverIntoBook key={leaving.key} balls={leaving.balls} reduced={reduced} onDone={endLeaving} />}
          {current?.balls.map((b, i) => (
            <BallGlyph key={i} ball={b} size={26} latest={i === current.balls.length - 1 && !current.isComplete} />
          ))}
          {Array.from({ length: slots }, (_, i) => (
            <BallGlyph key={`slot${i}`} ball={null} size={26} />
          ))}
          {!current && (
            <Text style={[t.type.caption, { color: c.textTertiary }]}>New over</Text>
          )}
        </Row>
        {!!current && (
          <Text
            accessibilityLabel={`${current.runs} runs this over`}
            style={[t.type.number, { fontSize: 15, color: c.textSecondary }]}
          >
            {current.runs}
          </Text>
        )}
      </View>
    </View>
  );
}

function BatterLine({
  label,
  line,
  onStrike,
  empty,
  onPress,
}: {
  label: string;
  line?: { runs: number; balls: number };
  onStrike: boolean;
  empty: boolean;
  /** Opens this batter's wagon wheel. */
  onPress?: () => void;
}) {
  const t = useTheme(),
    c = t.color;
  return (
    <Pressable
      accessible
      accessibilityRole={onPress && !empty ? "button" : undefined}
      accessibilityLabel={
        empty
          ? "Waiting for new batter"
          : `${label}${onStrike ? ", on strike" : ""}, ${line?.runs ?? 0} off ${line?.balls ?? 0} balls`
      }
      accessibilityHint={onPress && !empty ? "Shows where this batter has scored" : undefined}
      disabled={!onPress || empty}
      onPress={onPress}
      style={({ pressed }) => ({
        flex: 1,
        minWidth: 130,
        minHeight: 44,
        flexDirection: "row",
        alignItems: "baseline",
        gap: 6,
        opacity: pressed ? 0.7 : 1,
      })}
    >
      <View
        style={{
          width: 10,
          height: 10,
          borderRadius: 5,
          backgroundColor: onStrike ? c.accent : "transparent",
          borderWidth: onStrike ? 0 : 1.5,
          borderColor: c.textTertiary,
        }}
      />
      <Text
        numberOfLines={2}
        style={[
          onStrike ? t.type.headline : t.type.callout,
          { color: onStrike ? c.textPrimary : c.textSecondary, flexShrink: 1 },
        ]}
      >
        {empty ? "New batter" : label}
      </Text>
      {!!line && (
        <Text style={[t.type.number, { fontSize: 17, color: c.textPrimary }]}>
          {line.runs}
          <Text style={[t.type.caption, { color: c.textSecondary }]}> ({line.balls})</Text>
        </Text>
      )}
    </Pressable>
  );
}

/** Partnership and recent overs: context without a wall of stats. */
function Pulse({ inn }: { inn: Innings }) {
  const t = useTheme(),
    c = t.color,
    reduced = useReducedMotion();
  // Overs already in the book when the screen opened don't spring in; later ones do (moment 3).
  const [seenOvers] = useState(() => inn.overs.filter((o) => o.isComplete).length);
  const last = inn.fallOfWickets.at(-1),
    partnership = inn.runs - (last?.runs ?? 0),
    balls = inn.legalBalls - (last?.ballsIntoInnings ?? 0),
    recent = inn.overs.filter((o) => o.isComplete).slice(-4);
  if (!inn.legalBalls && !inn.overs.length) return null;
  return (
    <View style={{ flexDirection: "row", flexWrap: "wrap", justifyContent: "space-between", gap: t.space.m, paddingHorizontal: t.space.xs }}>
      <View accessible accessibilityLabel={`Partnership ${partnership} off ${balls} balls`} style={{ gap: 2 }}>
        <MicroLabel>Partnership</MicroLabel>
        <Text style={[t.type.number, { fontSize: 17, color: c.textPrimary }]}>
          {partnership} ({balls})
        </Text>
      </View>
      {recent.length > 0 && (
        <View style={{ gap: 4, alignItems: "flex-end" }}>
          <MicroLabel>Recent overs</MicroLabel>
          <Row gap={6}>
            {recent.map((o) => (
              <SpringIn key={o.number} animate={o.number > seenOvers} reduced={reduced}>
              <View
                accessible
                accessibilityLabel={`Over ${o.number}: ${o.runs} runs, ${o.wickets} ${o.wickets === 1 ? "wicket" : "wickets"}`}
                style={{
                  minWidth: 42,
                  alignItems: "center",
                  paddingVertical: 4,
                  paddingHorizontal: 6,
                  borderRadius: t.radius.chip,
                  backgroundColor: c.surface,
                  borderWidth: 1,
                  borderColor: c.stroke,
                }}
              >
                <Text style={[t.type.number, { fontSize: 15, color: o.wickets ? c.wicket : c.textPrimary }]}>
                  {o.runs}
                  {o.wickets ? `/${o.wickets}` : ""}
                </Text>
                <Text style={[t.type.micro, { color: c.textTertiary, textTransform: "none" }]}>ov {o.number}</Text>
              </View>
              </SpringIn>
            ))}
          </Row>
        </View>
      )}
    </View>
  );
}

/** Toss, openers, next batter and next bowler: the engine's prompts. */
function Prompts({
  state,
  stored,
  busy,
  name,
  onEvent,
}: {
  state: MatchState;
  stored: StoredMatch;
  busy: boolean;
  name: (id: string | null) => string;
  onEvent: (e: MatchEvent) => void;
}) {
  const m = stored.match;
  const [winner, setWinner] = useState(m.teams[0].id),
    [striker, setStriker] = useState(""),
    [partner, setPartner] = useState(""),
    [bowler, setBowler] = useState("");
  const choose = (ids: string[]) => ids.map((id) => ({ id, name: name(id) }));
  if (state.prompt === "toss")
    return (
      <Card micro="Before the first ball" title="Toss">
        <Choices label="Toss winner" values={m.teams} selected={winner} onSelect={setWinner} />
        <Row>
          {(["bat", "bowl"] as const).map((decision) => (
            <View key={decision} style={{ flex: 1, minWidth: 140 }}>
              <Button
                variant={decision === "bat" ? "primary" : "secondary"}
                title={`Choose to ${decision}`}
                disabled={busy}
                onPress={() => onEvent({ type: "toss", winner, decision })}
              />
            </View>
          ))}
        </Row>
      </Card>
    );
  if (state.prompt === "openers")
    return (
      <Card micro="New innings" title="Openers">
        <Choices label="Striker" values={choose(state.yetToBat)} selected={striker} onSelect={setStriker} />
        <Choices
          label="Non-striker"
          values={choose(state.yetToBat.filter((p) => p !== striker))}
          selected={partner}
          onSelect={setPartner}
        />
        <Choices label="Opening bowler" values={choose(state.eligibleBowlers)} selected={bowler} onSelect={setBowler} />
        <Button
          variant="primary"
          icon="play"
          title="Start innings"
          disabled={
            busy ||
            !state.yetToBat.includes(striker) ||
            !state.yetToBat.includes(partner) ||
            striker === partner ||
            !state.eligibleBowlers.includes(bowler)
          }
          onPress={() => {
            const batting = m.teams.find((t) => t.playerIDs.includes(striker))?.id;
            if (batting)
              onEvent({ type: "startInnings", batting, striker, nonStriker: partner, bowler });
          }}
        />
      </Card>
    );
  if (state.prompt === "newBatter")
    return (
      <Card micro="Wicket" title="Next batter">
        <Choices
          label="Next batter"
          values={choose(state.yetToBat)}
          onSelect={(player) => {
            if (!busy) onEvent({ type: "newBatter", player });
          }}
        />
      </Card>
    );
  if (state.prompt === "newBowler")
    return (
      <Card micro="Over complete" title="Next bowler">
        <Choices
          label="Next bowler"
          values={choose(state.eligibleBowlers)}
          onSelect={(player) => {
            if (!busy) onEvent({ type: "newBowler", player });
          }}
        />
      </Card>
    );
  return null;
}

type SheetMode = "bye" | "legBye" | "wicket" | "other";
/**
 * The one-thumb pad: 0 1 2 3 / 4 6 Wd Nb / B LB OUT Undo. No volt on any key.
 * Every key's hit area fills its whole cell, so the gaps between keys still take taps (panel
 * #9). At large text the keys drop to their minimum height and the gaps shrink (panel #3).
 */
function Keypad({
  match: m,
  state,
  readOnly,
  waiting = false,
  compact = false,
  canUndo,
  onEvent,
  onUndo,
  onSheet,
}: {
  match: StoredMatch["match"];
  state: MatchState;
  /** Saving or read only. Keys stay at full strength while saving (the save lock ignores taps). */
  busy: boolean;
  /** Only a read-only match dims the keys. */
  readOnly: boolean;
  /** Waiting for the next batter: scoring keys rest, Undo stays where it always is. */
  waiting?: boolean;
  compact?: boolean;
  canUndo: boolean;
  onEvent: (e: MatchEvent) => void;
  onUndo: () => void;
  onSheet: (mode: SheetMode) => void;
}) {
  const t = useTheme(),
    c = t.color,
    strong = t.name === "sunlight";
  const off = readOnly || waiting;
  const cell = { pad: compact ? 2 : t.space.xs / 2, height: compact ? target.min : target.key };
  const run = (r: number) =>
    onEvent({ type: "ball", batRuns: r, isBoundary: r === 4 || r === 6 });
  const runLabel = (r: number) =>
    r === 0 ? "Dot ball" : r === 4 ? "Four" : r === 6 ? "Six" : `${r} ${r === 1 ? "run" : "runs"}`;
  const walls = (["sideWall", "backWall", "roof"] as const).filter((w) => m.config.houseRules?.[w]);
  const runKey = (r: number, caption?: string) => (
    <Key
      key={r}
      cell={cell}
      title={String(r)}
      caption={caption}
      label={runLabel(r)}
      hint="Records the ball"
      fg={c.textPrimary}
      bg={c.surface}
      border={r >= 4 ? c.boundary : strong ? c.textPrimary : c.stroke}
      disabled={off}
      onPress={() => run(r)}
    />
  );
  const extraKey = (title: string, caption: string, label: string, hint: string, onPress: () => void) => (
    <Key
      key={title}
      cell={cell}
      title={title}
      caption={caption}
      label={label}
      hint={hint}
      small
      fg={c.warning}
      bg={strong ? c.surface : withAlpha(c.warning, 0.1)}
      border={strong ? c.warning : withAlpha(c.warning, 0.4)}
      disabled={off}
      onPress={onPress}
    />
  );
  const row = { flexDirection: "row" as const };
  return (
    <View testID="keypad" style={{ marginHorizontal: -cell.pad }}>
      {waiting && (
        <Text style={[t.type.callout, { color: c.textPrimary, fontWeight: "600", paddingHorizontal: cell.pad, paddingBottom: 4 }]}>
          Choose the next batter above to carry on.
        </Text>
      )}
      {walls.length > 0 && (
        <View style={row}>
          {walls.map((w) => {
            const rule = m.config.houseRules![w]!,
              out = !!rule.out && !state.isFreeHit,
              where = w === "sideWall" ? "Side wall" : w === "backWall" ? "Back wall" : "Roof";
            return (
              <Key
                key={w}
                cell={cell}
                title={out ? "OUT" : `+${rule.out ? 0 : (rule.runs ?? 0)}`}
                caption={where}
                label={out ? `${where}: out caught` : `${where}: ${rule.out ? 0 : (rule.runs ?? 0)} runs`}
                hint="Records the ball"
                small
                fg={out ? c.onWicket : c.textPrimary}
                bg={out ? c.wicket : c.surface}
                border={out ? c.wicket : c.strokeStrong}
                disabled={off}
                onPress={() =>
                  onEvent({
                    type: "ball",
                    wall: w,
                    batRuns: rule.out ? 0 : (rule.runs ?? 0),
                    ...(rule.out && !state.isFreeHit
                      ? { wicket: { kind: "caught", batter: state.striker! } }
                      : {}),
                  })
                }
              />
            );
          })}
        </View>
      )}
      <View style={row}>
        {runKey(0, "dot")}
        {runKey(1)}
        {runKey(2)}
        {runKey(3)}
      </View>
      <View style={row}>
        {runKey(4, "four")}
        {runKey(6, "six")}
        {extraKey("Wd", "wide", "Wide", "Records a wide", () => onEvent({ type: "ball", extra: "wide" }))}
        {extraKey("Nb", "no ball", "No-ball", "Records a no-ball", () => onEvent({ type: "ball", extra: "noBall" }))}
      </View>
      <View style={row}>
        {extraKey("B", "byes", "Byes", "Choose the byes", () => onSheet("bye"))}
        {extraKey("LB", "leg byes", "Leg byes", "Choose the leg byes", () => onSheet("legBye"))}
        <Key
          cell={cell}
          title="OUT"
          caption="wicket"
          label="Wicket"
          hint="Choose how the batter was out"
          small
          heavy
          fg={c.onWicket}
          bg={c.wicket}
          border={c.wicket}
          disabled={off}
          onPress={() => onSheet("wicket")}
        />
        <Key
          cell={cell}
          title="Undo"
          icon
          label="Undo last event"
          fg={c.textPrimary}
          bg="transparent"
          border={c.strokeStrong}
          disabled={!canUndo}
          onPress={onUndo}
        />
      </View>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel="Other runs, extras and wickets"
        accessibilityHint="Opens the full delivery form"
        disabled={off}
        onPress={() => onSheet("other")}
        style={{ minHeight: compact ? 32 : 36, alignItems: "center", justifyContent: "center", opacity: off ? 0.35 : 1 }}
      >
        <Text style={[t.type.caption, { color: c.textSecondary, fontWeight: "600" }]}>
          Other runs (5, 7…), extras with runs, run outs
        </Text>
      </Pressable>
    </View>
  );
}

function Key({
  cell,
  title,
  caption,
  label,
  hint,
  fg,
  bg,
  border,
  disabled,
  onPress,
  small = false,
  heavy = false,
  icon = false,
}: {
  /** The whole cell takes the tap; `pad` is the visual gap, `height` the key's minimum. */
  cell: { pad: number; height: number };
  title: string;
  caption?: string;
  label: string;
  hint?: string;
  fg: string;
  bg: string;
  border: string;
  disabled: boolean;
  onPress: () => void;
  small?: boolean;
  heavy?: boolean;
  icon?: boolean;
}) {
  const t = useTheme(),
    strong = t.name === "sunlight";
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={label}
      accessibilityHint={hint}
      accessibilityState={{ disabled }}
      disabled={disabled}
      onPress={onPress}
      style={{ flex: 1, padding: cell.pad, opacity: disabled ? 0.35 : 1 }}
    >
      {({ pressed }) => (
        <View
          style={{
            flex: 1,
            minHeight: cell.height,
            borderRadius: t.radius.key,
            borderCurve: "continuous",
            alignItems: "center",
            justifyContent: "center",
            backgroundColor: pressed ? t.color.surfaceHigh : bg,
            borderWidth: strong ? 2 : 1,
            borderColor: border,
            transform: [{ scale: pressed && !disabled ? 0.96 : 1 }],
          }}
        >
          {icon ? (
            <>
              <Icon name="undo" size={22} color={fg} />
              <Text maxFontSizeMultiplier={fontScaleCap.key} style={[t.type.micro, { color: fg }]}>
                {title}
              </Text>
            </>
          ) : (
            <>
              <Text
                maxFontSizeMultiplier={fontScaleCap.key}
                numberOfLines={1}
                adjustsFontSizeToFit
                // Never a speck: iOS shrinks text to fit and, with a fixed line height that can't fit,
                // keeps shrinking (Sunlight's 2 pt border left the 0–6 digits blank at AX sizes, panel rerun).
                minimumFontScale={0.6}
                style={[
                  t.type.key,
                  // A compact key (large text, small phone) gets a digit whose capped line fits its 48 pt.
                  (small || cell.height < target.key) && { fontSize: 22, lineHeight: 26 },
                  { color: fg, fontWeight: heavy || strong ? "900" : "700" },
                ]}
              >
                {title}
              </Text>
              {!!caption && cell.height >= target.key && (
                <Text
                  maxFontSizeMultiplier={fontScaleCap.key}
                  numberOfLines={1}
                  style={[t.type.micro, { color: fg, opacity: 0.85, textTransform: "none", letterSpacing: 0 }]}
                >
                  {caption}
                </Text>
              )}
            </>
          )}
        </View>
      )}
    </Pressable>
  );
}

/** Byes, leg byes, wickets and anything unusual: a sheet over the pad, then Record delivery. */
function DeliverySheet({
  mode,
  state,
  name,
  busy,
  error,
  onClose,
  onRecord,
}: {
  mode: SheetMode | null;
  state: MatchState;
  name: (id: string | null) => string;
  busy: boolean;
  /** Shown inside the sheet: it stays open after a failed save, with the scorer's input. */
  error: string;
  onClose: () => void;
  onRecord: (e: MatchEvent) => void | Promise<void>;
}) {
  const t = useTheme(),
    c = t.color;
  // The sheet is keyed by its mode, so each opening starts from these presets.
  const [extra, setExtra] = useState(
      mode === "bye" ? "bye" : mode === "legBye" ? "legBye" : "none",
    ),
    [batRuns, setBatRuns] = useState("0"),
    [extraRuns, setExtraRuns] = useState(mode === "bye" || mode === "legBye" ? "1" : "0"),
    [dismissal, setDismissal] = useState("none"),
    [out, setOut] = useState("");
  const wicketMode = mode === "wicket",
    title =
      mode === "bye" ? "Byes" : mode === "legBye" ? "Leg byes" : wicketMode ? "Wicket: how out?" : "Delivery";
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
  const dismissals = [
    ...(wicketMode ? [] : ["none"]),
    "bowled",
    "caught",
    "lbw",
    "runOut",
    "stumped",
    "hitWicket",
    "retiredOut",
    "obstructingField",
  ];
  return (
    <Modal
      visible={mode !== null}
      animationType="slide"
      presentationStyle="pageSheet"
      onRequestClose={onClose}
    >
      <SheetFrame
        title={title}
        onClose={onClose}
        // Pinned, so "Record wicket" stays put when Batter out appears (panel #9).
        footer={
          <>
            <ErrorText message={error} />
            <Button
              variant={dismissal !== "none" ? "destructive" : "primary"}
              title={dismissal !== "none" ? `Record wicket: ${dismissalWords[dismissal]}` : "Record delivery"}
              disabled={busy || (wicketMode && dismissal === "none")}
              onPress={() => void onRecord(ball())}
            />
          </>
        }
      >
        {wicketMode && state.isFreeHit && (
          <Body tone="warning" size="callout">Free hit: only a run out counts.</Body>
        )}
        <Choices
          label="Dismissal"
          values={worded(dismissals, dismissalWords)}
          selected={dismissal}
          onSelect={setDismissal}
        />
        {dismissal !== "none" && (
          <Choices
            label="Batter out"
            values={[state.striker, state.nonStriker]
              .filter((p): p is string => !!p)
              .map((id) => ({ id, name: name(id) }))}
            selected={out || state.striker || ""}
            onSelect={setOut}
          />
        )}
        <Choices
          label="Extra"
          values={worded(["none", "wide", "noBall", "bye", "legBye"], extraWords)}
          selected={extra}
          onSelect={setExtra}
        />
        <Row gap={12} style={{ alignItems: "flex-start" }}>
          <View style={{ flex: 1, minWidth: 140 }}>
            <NumberField label="Runs off bat" value={batRuns} onChangeText={setBatRuns} />
          </View>
          <View style={{ flex: 1, minWidth: 140 }}>
            <NumberField
              label={extra === "bye" || extra === "legBye" ? "Runs run" : "Additional extras (beyond penalty)"}
              value={extraRuns}
              onChangeText={setExtraRuns}
            />
          </View>
        </Row>
        <Text style={[t.type.caption, { color: c.textSecondary }]}>
          Recorded balls can be corrected later from Ball by ball.
        </Text>
      </SheetFrame>
    </Modal>
  );
}

function ActionsSheet({
  visible,
  onClose,
  items,
  sunlight,
  setSunlight,
  shotMode,
  setShotMode,
}: {
  visible: boolean;
  onClose: () => void;
  items: {
    title: string;
    icon: "swap" | "close" | "share" | "reload" | "flag";
    disabled: boolean;
    destructive?: boolean;
    onPress: () => void;
  }[];
  sunlight: boolean;
  setSunlight: (v: boolean) => void;
  shotMode: ShotPrompt;
  setShotMode: (mode: ShotPrompt) => void;
}) {
  return (
    <Modal visible={visible} animationType="slide" presentationStyle="pageSheet" onRequestClose={onClose}>
      <SheetFrame title="Match actions" onClose={onClose}>
        <Card>
          <RowSwitch
            label="Sunlight mode"
            caption="Black on white with heavier keys, for scoring in bright sun"
            value={sunlight}
            onValueChange={setSunlight}
          />
          <Choices
            label="Ask where the ball went"
            values={(["off", "boundaries", "every"] as const).map((id) => ({ id, name: shotPromptWords[id] }))}
            selected={shotMode}
            onSelect={(v) => setShotMode(v as ShotPrompt)}
          />
        </Card>
        {items
          .filter((item) => !item.destructive)
          .map((item) => (
            <Button
              key={item.title}
              title={item.title}
              icon={item.icon}
              disabled={item.disabled}
              onPress={() => {
                onClose();
                item.onPress();
              }}
            />
          ))}
        {/* Destructive actions sit apart, under their own heading (panel #9: End innings was right under Reload). */}
        <View style={{ marginTop: 24, gap: 8 }}>
          <MicroLabel>Ends the innings</MicroLabel>
          {items
            .filter((item) => item.destructive)
            .map((item) => (
              <Button
                key={item.title}
                title={item.title}
                icon={item.icon}
                variant="destructive"
                disabled={item.disabled}
                onPress={() => {
                  onClose();
                  item.onPress();
                }}
              />
            ))}
        </View>
      </SheetFrame>
    </Modal>
  );
}

/**
 * An on/off setting where the whole row takes the tap (panel #9: the Sunlight switch only
 * answered on one half). Spoken as one switch with its state.
 */
function RowSwitch({
  label,
  caption,
  value,
  onValueChange,
}: {
  label: string;
  caption?: string;
  value: boolean;
  onValueChange: (v: boolean) => void;
}) {
  const t = useTheme();
  return (
    <Pressable
      accessibilityRole="switch"
      accessibilityLabel={label}
      accessibilityHint={caption}
      accessibilityState={{ checked: value }}
      onPress={() => onValueChange(!value)}
      style={({ pressed }) => ({
        flexDirection: "row",
        alignItems: "center",
        gap: t.space.s,
        minHeight: target.min,
        opacity: pressed ? 0.75 : 1,
      })}
    >
      <View style={{ flex: 1, gap: 2 }}>
        <Text style={[t.type.body, { color: t.color.textPrimary }]}>{label}</Text>
        {!!caption && <Text style={[t.type.caption, { color: t.color.textSecondary }]}>{caption}</Text>}
      </View>
      <View pointerEvents="none" accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
        <Switch
          value={value}
          trackColor={{ true: t.color.accent, false: t.color.strokeStrong }}
          thumbColor={t.dark && value ? t.color.onAccent : undefined}
          ios_backgroundColor={t.color.strokeStrong}
        />
      </View>
    </Pressable>
  );
}

function SheetFrame({
  title,
  onClose,
  children,
  footer,
}: {
  title: string;
  onClose: () => void;
  children: ReactNode;
  /** Pinned under the scroll, so the main action never moves as the form above it grows. */
  footer?: ReactNode;
}) {
  const t = useTheme();
  return (
    <View style={{ flex: 1, backgroundColor: t.color.backgroundRaised }}>
      <View
        style={{
          flexDirection: "row",
          alignItems: "center",
          padding: t.space.m,
          gap: t.space.s,
        }}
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
        contentContainerStyle={{ padding: t.space.m, paddingTop: 0, gap: t.space.m, paddingBottom: t.space.xxl }}
        keyboardShouldPersistTaps="handled"
      >
        {children}
      </ScrollView>
      {!!footer && (
        <View
          style={{
            padding: t.space.m,
            paddingBottom: t.space.l,
            gap: t.space.xs,
            borderTopWidth: 1,
            borderTopColor: t.color.stroke,
            backgroundColor: t.color.backgroundRaised,
          }}
        >
          {footer}
        </View>
      )}
    </View>
  );
}

/** One innings: batting and bowling as rows with spoken labels. Records, so no badges. */
function Scorecard({
  inn,
  index,
  name,
  hand,
  teams,
  shots,
  onOpenBall,
}: {
  inn: Innings;
  index: number;
  name: (id: string | null) => string;
  hand: (id: string | null) => string | null;
  teams: ScoringTeam[];
  /** This innings' placed shots. */
  shots: WheelShot[];
  onOpenBall?: (eventIndex: number) => void;
}) {
  const t = useTheme(),
    c = t.color;
  const team = teams.find((x) => x.id === inn.battingTeam);
  const [batter, setBatter] = useState("");
  const withShots = inn.batting.map((b) => b.player).filter((p) => shots.some((s) => s.batter === p));
  const shown = batter ? shots.filter((s) => s.batter === batter) : shots;
  const cell = (text: string | number, width: number, strong = false) => (
    <Text style={[t.type.number, { fontSize: 15, width, textAlign: "right", color: strong ? c.textPrimary : c.textSecondary }]}>
      {text}
    </Text>
  );
  const header = (labels: string[], widths: number[], first: string) => (
    <View style={{ flexDirection: "row", alignItems: "center" }} importantForAccessibility="no-hide-descendants" accessibilityElementsHidden>
      <View style={{ flex: 1 }}>
        <MicroLabel>{first}</MicroLabel>
      </View>
      {labels.map((l, i) => (
        <Text key={l} style={[t.type.micro, { width: widths[i], textAlign: "right", color: c.textTertiary }]}>
          {l}
        </Text>
      ))}
    </View>
  );
  return (
    <Card
      stripe={team?.colorHex}
      micro={`Innings ${index + 1}`}
      title={`${team?.name ?? ""} ${inn.runs}/${inn.wickets} (${inn.oversText})`}
    >
      {header(["R", "B"], [40, 40], "Batting")}
      {inn.batting.map((p) => {
        const how =
          p.dismissal ? dismissalWords[p.dismissal] ?? p.dismissal : p.retiredHurt ? "retired hurt" : p.retiredAtCap ? "retired at cap" : "not out";
        return (
          <View
            key={p.player}
            accessible
            accessibilityLabel={`${name(p.player)}, ${p.runs}${p.out ? "" : " not out"} off ${p.balls} balls${p.out ? `, ${how}` : ""}`}
            style={{ flexDirection: "row", alignItems: "center", minHeight: 32 }}
          >
            <View style={{ flex: 1 }}>
              <Text style={[t.type.callout, { color: c.textPrimary, fontWeight: "600" }]}>{name(p.player)}</Text>
              <Text style={[t.type.caption, { color: c.textSecondary }]}>{how}</Text>
            </View>
            {cell(`${p.runs}${p.out ? "" : "*"}`, 40, true)}
            {cell(p.balls, 40)}
          </View>
        );
      })}
      <Text style={[t.type.caption, { color: c.textSecondary }]}>Extras {inn.extras.total}</Text>
      {shots.length > 0 && (
        <View testID={`scorecard.wheel.${index}`} style={{ gap: t.space.s }}>
          <View style={{ height: 1, backgroundColor: c.stroke }} />
          <Choices
            label="Wagon wheel"
            values={[{ id: "", name: "All batters" }, ...withShots.map((p) => ({ id: p, name: name(p) }))]}
            selected={batter}
            onSelect={setBatter}
          />
          <WagonWheel
            key={batter || "all"}
            title={batter ? name(batter) : `Innings ${index + 1}`}
            hand={batter ? hand(batter) : null}
            shots={shown}
            describe={(s) => `${name(s.batter)}${s.bowler ? ` off ${name(s.bowler)}` : ""}`}
            onOpenBall={onOpenBall}
          />
          {!batter && withShots.some((p) => hand(p) === "LEFT") && (
            <Text style={[t.type.caption, { color: c.textTertiary }]}>
              All batters are drawn as a right-hander sees the field. Pick a left-hander to see theirs mirrored.
            </Text>
          )}
        </View>
      )}
      <View style={{ height: 1, backgroundColor: c.stroke }} />
      {header(["O", "M", "R", "W"], [40, 32, 36, 32], "Bowling")}
      {inn.bowling.map((p) => (
        <View
          key={p.player}
          accessible
          accessibilityLabel={`${name(p.player)}, ${p.oversText} overs, ${p.maidens} maidens, ${p.runs} runs, ${p.wickets} wickets`}
          style={{ flexDirection: "row", alignItems: "center", minHeight: 32 }}
        >
          <Text style={[t.type.callout, { color: c.textPrimary, flex: 1 }]}>{name(p.player)}</Text>
          {cell(p.oversText, 40)}
          {cell(p.maidens, 32)}
          {cell(p.runs, 36)}
          {cell(p.wickets, 32, true)}
        </View>
      ))}
    </Card>
  );
}
