import { useCallback, useMemo, useRef, useState } from "react";
import { router, useFocusEffect } from "expo-router";
import type {
  ScoringPlayer,
  ScoringTeam,
} from "@crick-routes/core/src/scoring/types";
import {
  careerStats,
  leaderboard,
  type FormatFilter,
} from "@crick-routes/core/src/scoring/stats";
import { database } from "../../data/database";
import type { Roster } from "../../data/rosterRepository";
import type { StoredMatch } from "../../data/matchRepository";
import { CareerWheelSection } from "./CareerWheelSection";
import { TeamView } from "./TeamView";
import { Text, View } from "react-native";
import {
  Screen,
  Card,
  Body,
  Button,
  Choices,
  ErrorText,
  IconButton,
  ListRow,
  StatBlock,
  Row,
  EmptyState,
  Tag,
  wholeWords,
} from "../../components/ui";
import { useTheme, withAlpha, plural } from "../../design";
import { PlayerEditorSheet, TeamEditorSheet } from "./TeamEditor";
import { announce } from "../../components/a11y";
import { nextColour } from "./teamEditing";
import { PractiseSection } from "../practice/PractiseSection";

const initials = (name: string) =>
  name
    .split(/\s+/)
    .filter(Boolean)
    .slice(0, 2)
    .map((w) => w[0]!.toUpperCase())
    .join("") || "?";

/** Initials in a disc with the team colour as a ring (juniors appear by initials). */
function Initials({ name, color }: { name: string; color?: string }) {
  const t = useTheme();
  return (
    <View
      style={{
        width: 40,
        height: 40,
        borderRadius: 20,
        alignItems: "center",
        justifyContent: "center",
        backgroundColor: color ? withAlpha(color, 0.18) : t.color.surfaceHigh,
        borderWidth: 2,
        borderColor: color ?? t.color.strokeStrong,
      }}
    >
      <Text {...wholeWords} style={[t.type.headline, { color: t.color.textPrimary }]}>{initials(name)}</Text>
    </View>
  );
}
const uid = (prefix: string) =>
  `${prefix}_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
const choiceWords: Record<string, string> = {
  batter: "Batter",
  bowler: "Bowler",
  allRounder: "All-rounder",
  wicketKeeper: "Wicket-keeper",
  RIGHT: "Right-handed",
  LEFT: "Left-handed",
  pace: "Pace",
  spin: "Spin",
  none: "Doesn't bowl",
};
export default function TeamsScreen() {
  const [roster, setRoster] = useState<Roster | null>(null),
    [matches, setMatches] = useState<StoredMatch[]>([]),
    [error, setError] = useState(""),
    [notice, setNotice] = useState(""),
    [busy, setBusy] = useState(false),
    [team, setTeam] = useState<ScoringTeam | null>(null),
    // The team whose own page is open (panel #7); Edit opens the sheet from there.
    [teamView, setTeamView] = useState<string | null>(null),
    [player, setPlayer] = useState<ScoringPlayer | null>(null),
    [memberships, setMemberships] = useState<string[]>([]),
    [profile, setProfile] = useState<string | null>(null),
    [juniors, setJuniors] = useState<ReadonlySet<string>>(new Set()),
    [filter, setFilter] = useState<FormatFilter>("standard");
  const lock = useRef(false);
  const refresh = useCallback(() => {
    let live = true;
    database()
      .then(async (db) => ({
        r: await db.roster.get(),
        m: await db.matches.list(),
        j: await db.privacy.juniors(),
      }))
      .then((v) => {
        if (live) {
          setRoster(v.r);
          setMatches(v.m);
          setJuniors(v.j);
          setError("");
        }
      })
      .catch((e) => {
        if (live) setError(String(e.message ?? e));
      });
    return () => {
      live = false;
    };
  }, []);
  useFocusEffect(refresh);
  /**
   * Saves the roster; `done` is the confirmation shown and spoken afterwards (panel #8).
   * `junior` sets a player's junior flag first, so a failed roster save never leaves a player
   * shared by full name when they were just marked junior.
   */
  async function save(next: Roster, done = "Saved.", junior?: { id: string; value: boolean }) {
    if (lock.current) return;
    lock.current = true;
    setBusy(true);
    setNotice("");
    try {
      const db = await database();
      if (junior) {
        await db.privacy.setJunior(junior.id, junior.value);
        setJuniors(await db.privacy.juniors());
      }
      setRoster(await db.roster.save(next));
      setTeam(null);
      setPlayer(null);
      setError("");
      setNotice(done);
      announce(done);
    } catch (e) {
      setError(e instanceof Error ? e.message : "Unable to save roster.");
    } finally {
      lock.current = false;
      setBusy(false);
    }
  }
  function editPlayer(p: ScoringPlayer) {
    setError("");
    setPlayer({ ...p });
    setMemberships(
      roster!.teams.filter((t) => t.playerIDs.includes(p.id)).map((t) => t.id),
    );
    setTeam(null);
  }
  // Statistics only change when the roster or matches do, never while you type.
  const knownPlayers = useMemo(
    () => [
      ...new Map(
        [
          ...matches.flatMap((r) => r.match.players),
          ...(roster?.players ?? []),
        ].map((p) => [p.id, p]),
      ).values(),
    ],
    [matches, roster],
  );
  const leaders = useMemo(
    () => leaderboard("runs", knownPlayers, matches.map((m) => m.match)),
    [knownPlayers, matches],
  );
  const selected = knownPlayers.find((p) => p.id === profile),
    stats = useMemo(
      () => (profile ? careerStats(matches.map((m) => m.match), profile, filter) : null),
      [profile, matches, filter],
    );
  return (
    <Screen
      title="Teams"
      eyebrow="Teams & players"
      trailing={
        <IconButton
          icon="share"
          text="Import"
          label="Import shared team"
          hint="Opens Share & import, to add a team from another phone"
          onPress={() => router.push("/share")}
        />
      }
    >
      {/* While a team or player is open, the error shows in its sheet, next to Save. */}
      <ErrorText message={team || player ? "" : error} />
      {!!notice && !team && !player && (
        <Body tone="primary" size="callout">
          {notice}
        </Body>
      )}
      {roster && team && (
        <TeamEditorSheet
          key={team.id}
          initial={team}
          isSaved={roster.teams.some((t) => t.id === team.id)}
          teams={roster.teams}
          players={roster.players}
          busy={busy}
          error={error}
          onClose={() => {
            setTeam(null);
            setError("");
          }}
          onSave={(next) =>
            void save({
              ...roster,
              teams: [...roster.teams.filter((t) => t.id !== next.id), next],
            }, `Saved ${next.name}.`)
          }
          onShare={(t) => {
            setTeam(null);
            router.push({ pathname: "/share", params: { teamId: t.id } });
          }}
          onDelete={(t) =>
            void save({ ...roster, teams: roster.teams.filter((x) => x.id !== t.id) }, `Deleted ${t.name}.`)
          }
        />
      )}
      {roster && player && (
        <PlayerEditorSheet
          key={player.id}
          initial={player}
          initialTeams={memberships}
          initialJunior={juniors.has(player.id)}
          isSaved={roster.players.some((p) => p.id === player.id)}
          teams={roster.teams}
          busy={busy}
          error={error}
          onClose={() => {
            setPlayer(null);
            setError("");
          }}
          onSave={(next, teamIds, junior) =>
            void save({
              ...roster,
              players: [...roster.players.filter((p) => p.id !== next.id), next],
              teams: roster.teams.map((t) => ({
                ...t,
                playerIDs: teamIds.includes(t.id)
                  ? t.playerIDs.includes(next.id)
                    ? t.playerIDs
                    : [...t.playerIDs, next.id]
                  : t.playerIDs.filter((id) => id !== next.id),
              })),
            }, `Saved ${next.name}.`, { id: next.id, value: junior })
          }
          // A deleted player keeps their junior flag: their past scorecards still name them.
          onDelete={(gone) =>
            void save({
              ...roster,
              players: roster.players.filter((p) => p.id !== gone.id),
              teams: roster.teams.map((t) => ({
                ...t,
                playerIDs: t.playerIDs.filter((id) => id !== gone.id),
              })),
            }, `Deleted ${gone.name}.`)
          }
        />
      )}
      {!!error && (
        <Button title="Reload saved roster" disabled={busy} onPress={refresh} />
      )}
      {!roster ? (
        <Body>Loading roster…</Body>
      ) : !selected && roster.teams.some((t) => t.id === teamView) ? (
        <TeamView
          team={roster.teams.find((t) => t.id === teamView)!}
          players={roster.players}
          matches={matches}
          onBack={() => setTeamView(null)}
          onEdit={() => {
            const t = roster.teams.find((x) => x.id === teamView)!;
            setError("");
            setTeam({ ...t, playerIDs: [...t.playerIDs] });
            setPlayer(null);
          }}
          onShare={() => router.push({ pathname: "/share", params: { teamId: teamView! } })}
          onOpenPlayer={(id) => setProfile(id)}
        />
      ) : (
        <>
          {selected && stats ? (
            <>
              <Button
                variant="quiet"
                icon="chevronLeft"
                title="Back to roster"
                onPress={() => setProfile(null)}
              />
              <Card title={selected.name} micro="Player profile">
                {juniors.has(selected.id) && (
                  <Tag kind="neutral" text="Junior · initials on shares" />
                )}
                {[selected.role, selected.battingHand, selected.bowlingStyle].some(Boolean) && (
                  <Body>
                    {[selected.role, selected.battingHand, selected.bowlingStyle]
                      .filter((v): v is NonNullable<typeof v> => !!v)
                      .map((v) => choiceWords[v] ?? v)
                      .join(" · ")}
                  </Body>
                )}
                <Choices
                  label="Statistics format"
                  values={[
                    { id: "standard", name: "Standard" },
                    { id: "houseRules", name: "House rules" },
                    { id: "all", name: "All" },
                  ]}
                  selected={filter}
                  onSelect={(v) => setFilter(v as FormatFilter)}
                />
                <Row gap={16} style={{ alignItems: "flex-start" }}>
                  <StatBlock
                    size="display"
                    label="Runs"
                    value={String(stats.batting.runs)}
                    caption={`${plural(stats.batting.innings, "innings")} · ${plural(stats.batting.balls, "ball")}`}
                  />
                  <StatBlock
                    label="Average"
                    value={stats.batting.average?.toFixed(2) ?? "—"}
                    caption={plural(stats.batting.notOuts, "not out")}
                  />
                  <StatBlock label="Strike rate" value={stats.batting.strikeRate?.toFixed(1) ?? "—"} />
                  <StatBlock
                    label="Highest"
                    value={
                      stats.batting.innings
                        ? `${stats.batting.highest}${stats.batting.highestNotOut ? "*" : ""}`
                        : "—"
                    }
                    caption={`${plural(stats.batting.fours, "four")} · ${plural(stats.batting.sixes, "six")}`}
                    accessibilityLabel={`Highest score: ${stats.batting.innings ? `${stats.batting.highest}${stats.batting.highestNotOut ? " not out" : ""}` : "none yet"}, ${plural(stats.batting.fours, "four")}, ${plural(stats.batting.sixes, "six")}`}
                  />
                </Row>
                <Row gap={16} style={{ alignItems: "flex-start" }}>
                  <StatBlock label="Wickets" value={String(stats.bowling.wickets)} />
                  <StatBlock label="Economy" value={stats.bowling.economy?.toFixed(2) ?? "—"} />
                  <StatBlock
                    label="Best"
                    value={
                      stats.bowling.bestWickets === null
                        ? "—"
                        : `${stats.bowling.bestWickets}/${stats.bowling.bestRuns}`
                    }
                    accessibilityLabel={`Best bowling: ${stats.bowling.bestWickets === null ? "none yet" : `${stats.bowling.bestWickets} for ${stats.bowling.bestRuns}`}`}
                  />
                  <StatBlock label="Matches" value={String(stats.batting.matches)} />
                </Row>
                <CareerWheelSection player={selected} matches={matches.map((m) => m.match)} filter={filter} />
                {stats.skippedMatchIds.length > 0 && (
                  <Body>
                    {stats.skippedMatchIds.length} unreadable matches excluded.
                  </Body>
                )}
                <Button
                  icon="stumps"
                  title="Dismissals & practice clips"
                  onPress={() =>
                    router.push({
                      pathname: "/dismissals",
                      params: { playerId: selected.id, format: filter },
                    })
                  }
                />
                {roster.players.some((p) => p.id === profile) && (
                  <Button
                    title="Edit player"
                    onPress={() => editPlayer(selected)}
                  />
                )}
              </Card>
              {/* A coach opens a player and sees what to work on next (4c). */}
              <PractiseSection key={selected.id} playerId={selected.id} owner={selected.name} />
            </>
          ) : (
            <>
              <Card title="Your teams">
                {!roster.teams.length && (
                  <EmptyState
                    art="teams"
                    title="No teams yet"
                    message="Add your club or net group once. Matches keep their own snapshot of each team."
                  >
                    <Button
                      variant="quiet"
                      icon="play"
                      title="Or set up a whole first match"
                      onPress={() => router.push("/first-match")}
                    />
                  </EmptyState>
                )}
                {roster.teams.map((t) => (
                  <ListRow
                    key={t.id}
                    leading={<Initials name={t.shortName || t.name} color={t.colorHex} />}
                    title={t.name}
                    caption={`${t.shortName} · ${t.playerIDs.length} ${t.playerIDs.length === 1 ? "player" : "players"}`}
                    accessibilityLabel={`${t.shortName} · ${t.name} · ${plural(t.playerIDs.length, "player")}`}
                    accessibilityHint="Opens the team: squad, recent matches and top performers"
                    onPress={() => setTeamView(t.id)}
                  />
                ))}
                <Button
                  variant={roster.teams.length ? "secondary" : "primary"}
                  icon="plus"
                  title="New team"
                  onPress={() => {
                    setError("");
                    setTeam({
                      id: uid("team"),
                      name: "",
                      shortName: "",
                      colorHex: nextColour(roster.teams),
                      playerIDs: [],
                    });
                    setPlayer(null);
                  }}
                />
              </Card>
              <Card title="Players">
                {!roster.players.length && (
                  <Body size="callout">No players yet. Add them once and pick them for any team.</Body>
                )}
                {roster.players.map((p) => (
                  <ListRow
                    key={p.id}
                    leading={
                      <Initials
                        name={p.name}
                        color={roster.teams.find((t) => t.playerIDs.includes(p.id))?.colorHex}
                      />
                    }
                    title={p.name}
                    // The team's short name sits next to the ring colour, so the team isn't
                    // shown by colour alone (panel #10).
                    caption={
                      [
                        roster.teams
                          .filter((t) => t.playerIDs.includes(p.id))
                          .map((t) => t.shortName || t.name)
                          .join(", "),
                        ...[p.role, p.battingHand, p.bowlingStyle]
                          .filter((v): v is NonNullable<typeof v> => !!v)
                          .map((v) => choiceWords[v] ?? v),
                        juniors.has(p.id) ? "Junior" : "",
                      ]
                        .filter(Boolean)
                        .join(" · ") || undefined
                    }
                    onPress={() => {
                      setProfile(p.id);
                      setTeam(null);
                      setPlayer(null);
                    }}
                  />
                ))}
                <Button
                  icon="plus"
                  title="New player"
                  onPress={() => editPlayer({ id: uid("player"), name: "" })}
                />
              </Card>
              <Card title="Run leaders · standard cricket">
                {leaders.map((row, i) => (
                  <ListRow
                    key={row.player}
                    leading={<RankNumeral rank={i + 1} />}
                    title={knownPlayers.find((p) => p.id === row.player)?.name ?? ""}
                    accessibilityLabel={`${i + 1}. ${knownPlayers.find((p) => p.id === row.player)?.name}, ${plural(row.value, "run")}`}
                    trailing={<RunsValue value={row.value} />}
                    onPress={() => setProfile(row.player)}
                  />
                ))}
                {!matches.length && (
                  <Body>Save a match to start building career statistics.</Body>
                )}
              </Card>
            </>
          )}
        </>
      )}
    </Screen>
  );
}

function RankNumeral({ rank }: { rank: number }) {
  const t = useTheme();
  return (
    <Text {...wholeWords} style={[t.type.number, { width: 32, textAlign: "center", color: t.color.textSecondary }]}>
      {rank}
    </Text>
  );
}

function RunsValue({ value }: { value: number }) {
  const t = useTheme();
  return <Text {...wholeWords} style={[t.type.number, { color: t.color.textPrimary }]}>{value}</Text>;
}
