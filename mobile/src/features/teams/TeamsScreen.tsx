import { useCallback, useRef, useState } from "react";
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
import { Alert, Text, View } from "react-native";
import {
  Screen,
  Card,
  Body,
  Button,
  Field,
  Choices,
  ErrorText,
  IconButton,
  ListRow,
  StatBlock,
  Row,
  EmptyState,
} from "../../components/ui";
import { useTheme, withAlpha } from "../../design";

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
      <Text style={[t.type.headline, { color: t.color.textPrimary }]}>{initials(name)}</Text>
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
const optionalChoices = (values: string[]) => [
  { id: "", name: "Not set" },
  ...values.map((id) => ({ id, name: choiceWords[id] ?? id })),
];
export default function TeamsScreen() {
  const [roster, setRoster] = useState<Roster | null>(null),
    [matches, setMatches] = useState<StoredMatch[]>([]),
    [error, setError] = useState(""),
    [busy, setBusy] = useState(false),
    [team, setTeam] = useState<ScoringTeam | null>(null),
    [player, setPlayer] = useState<ScoringPlayer | null>(null),
    [memberships, setMemberships] = useState<string[]>([]),
    [profile, setProfile] = useState<string | null>(null),
    [filter, setFilter] = useState<FormatFilter>("standard");
  const lock = useRef(false);
  const refresh = useCallback(() => {
    let live = true;
    database()
      .then(async (db) => ({
        r: await db.roster.get(),
        m: await db.matches.list(),
      }))
      .then((v) => {
        if (live) {
          setRoster(v.r);
          setMatches(v.m);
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
  async function save(next: Roster) {
    if (lock.current) return;
    lock.current = true;
    setBusy(true);
    try {
      setRoster(await (await database()).roster.save(next));
      setTeam(null);
      setPlayer(null);
      setError("");
    } catch (e) {
      setError(e instanceof Error ? e.message : "Unable to save roster.");
    } finally {
      lock.current = false;
      setBusy(false);
    }
  }
  function editPlayer(p: ScoringPlayer) {
    setPlayer({ ...p });
    setMemberships(
      roster!.teams.filter((t) => t.playerIDs.includes(p.id)).map((t) => t.id),
    );
    setTeam(null);
    setProfile(null);
  }
  const knownPlayers = [
    ...new Map(
      [
        ...matches.flatMap((r) => r.match.players),
        ...(roster?.players ?? []),
      ].map((p) => [p.id, p]),
    ).values(),
  ];
  const selected = knownPlayers.find((p) => p.id === profile),
    stats = profile
      ? careerStats(
          matches.map((m) => m.match),
          profile,
          filter,
        )
      : null;
  return (
    <Screen
      title="Teams"
      eyebrow="Teams & players"
      trailing={
        <IconButton icon="share" label="Import shared team" onPress={() => router.push("/share")} />
      }
    >
      {/* While a team or player is open, the error shows next to its Save button instead. */}
      <ErrorText message={team || player ? "" : error} />
      {!!error && (
        <Button title="Reload saved roster" disabled={busy} onPress={refresh} />
      )}
      {!roster ? (
        <Body>Loading roster…</Body>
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
                <Body>
                  {[selected.role, selected.battingHand, selected.bowlingStyle]
                    .filter(Boolean)
                    .join(" · ") || "Player profile"}
                </Body>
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
                    caption={`${stats.batting.innings} innings · ${stats.batting.balls} balls`}
                  />
                  <StatBlock
                    label="Average"
                    value={stats.batting.average?.toFixed(2) ?? "—"}
                    caption={`${stats.batting.notOuts} not outs`}
                  />
                  <StatBlock label="Strike rate" value={stats.batting.strikeRate?.toFixed(1) ?? "—"} />
                  <StatBlock
                    label="Highest"
                    value={
                      stats.batting.innings
                        ? `${stats.batting.highest}${stats.batting.highestNotOut ? "*" : ""}`
                        : "—"
                    }
                    caption={`${stats.batting.fours} fours · ${stats.batting.sixes} sixes`}
                    accessibilityLabel={`Highest score: ${stats.batting.innings ? `${stats.batting.highest}${stats.batting.highestNotOut ? " not out" : ""}` : "none yet"}, ${stats.batting.fours} fours, ${stats.batting.sixes} sixes`}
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
                    accessibilityLabel={`${t.shortName} · ${t.name} · ${t.playerIDs.length} players`}
                    onPress={() => {
                      setTeam({ ...t, playerIDs: [...t.playerIDs] });
                      setPlayer(null);
                    }}
                  />
                ))}
                <Button
                  variant={roster.teams.length ? "secondary" : "primary"}
                  icon="plus"
                  title="New team"
                  onPress={() => {
                    setTeam({
                      id: uid("team"),
                      name: "",
                      shortName: "",
                      colorHex: "#F97316",
                      playerIDs: [],
                    });
                    setPlayer(null);
                  }}
                />
              </Card>
              {team && (
                <Card title="Team details">
                  <Field
                    label="Team name"
                    value={team.name}
                    onChangeText={(name) => setTeam({ ...team, name })}
                    maxLength={80}
                  />
                  <Field
                    label="Abbreviation"
                    value={team.shortName}
                    onChangeText={(shortName) =>
                      setTeam({ ...team, shortName: shortName.toUpperCase() })
                    }
                    maxLength={6}
                  />
                  <Choices
                    label="Team colour"
                    values={[
                      "#F97316",
                      "#38BDF8",
                      "#EF4444",
                      "#818CF8",
                      "#14B8A6",
                      "#EAB308",
                    ].map((id, i) => ({
                      id,
                      name: [
                        "Ember",
                        "Sky",
                        "Crimson",
                        "Indigo",
                        "Teal",
                        "Gold",
                      ][i],
                    }))}
                    selected={team.colorHex}
                    onSelect={(colorHex) => setTeam({ ...team, colorHex })}
                  />
                  <Body size="callout">Select players in batting order.</Body>
                  {roster.players.map((p) => (
                    <Button
                      key={p.id}
                      title={`${team.playerIDs.includes(p.id) ? `${team.playerIDs.indexOf(p.id) + 1}. ` : ""}${p.name}`}
                      selected={team.playerIDs.includes(p.id)}
                      onPress={() =>
                        setTeam({
                          ...team,
                          playerIDs: team.playerIDs.includes(p.id)
                            ? team.playerIDs.filter((id) => id !== p.id)
                            : [...team.playerIDs, p.id],
                        })
                      }
                    />
                  ))}
                  <ErrorText message={error} />
                  <Button
                    variant="primary"
                    title="Save team"
                    disabled={busy}
                    onPress={() =>
                      void save({
                        ...roster,
                        teams: [
                          ...roster.teams.filter((t) => t.id !== team.id),
                          team,
                        ],
                      })
                    }
                  />
                  <Button
                    variant="quiet"
                    title="Cancel"
                    onPress={() => setTeam(null)}
                    disabled={busy}
                  />
                  {roster.teams.some((t) => t.id === team.id) && (
                    <>
                      <Button
                        icon="share"
                        title="Share saved team"
                        disabled={busy}
                        onPress={() =>
                          router.push({
                            pathname: "/share",
                            params: { teamId: team.id },
                          })
                        }
                      />
                      <Button
                        variant="destructive"
                        title="Delete team"
                        disabled={busy}
                        onPress={() =>
                          Alert.alert(
                            "Delete team?",
                            "Past matches keep their team snapshots.",
                            [
                              { text: "Cancel", style: "cancel" },
                              {
                                text: "Delete",
                                style: "destructive",
                                onPress: () =>
                                  void save({
                                    ...roster,
                                    teams: roster.teams.filter(
                                      (t) => t.id !== team.id,
                                    ),
                                  }),
                              },
                            ],
                          )
                        }
                      />
                    </>
                  )}
                </Card>
              )}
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
                    caption={
                      [p.role, p.battingHand, p.bowlingStyle]
                        .filter((v): v is NonNullable<typeof v> => !!v)
                        .map((v) => choiceWords[v] ?? v)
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
              {player && (
                <Card title="Player details">
                  <Field
                    label="Player name"
                    value={player.name}
                    onChangeText={(name) => setPlayer({ ...player, name })}
                    maxLength={120}
                  />
                  {(["role", "battingHand", "bowlingStyle"] as const).map(
                    (key) => (
                      <Choices
                        key={key}
                        label={
                          {
                            role: "Role",
                            battingHand: "Batting hand",
                            bowlingStyle: "Bowling style",
                          }[key]
                        }
                        values={optionalChoices(
                          {
                            role: [
                              "batter",
                              "bowler",
                              "allRounder",
                              "wicketKeeper",
                            ],
                            battingHand: ["RIGHT", "LEFT"],
                            bowlingStyle: ["pace", "spin", "none"],
                          }[key],
                        )}
                        selected={player[key] ?? ""}
                        onSelect={(v) =>
                          setPlayer({ ...player, [key]: v || undefined })
                        }
                      />
                    ),
                  )}
                  <Body size="callout">Teams</Body>
                  {roster.teams.map((t) => (
                    <Button
                      key={t.id}
                      title={t.name}
                      selected={memberships.includes(t.id)}
                      onPress={() =>
                        setMemberships(
                          memberships.includes(t.id)
                            ? memberships.filter((id) => id !== t.id)
                            : [...memberships, t.id],
                        )
                      }
                    />
                  ))}
                  <ErrorText message={error} />
                  <Button
                    variant="primary"
                    title="Save player"
                    disabled={busy}
                    onPress={() =>
                      void save({
                        ...roster,
                        players: [
                          ...roster.players.filter((p) => p.id !== player.id),
                          player,
                        ],
                        teams: roster.teams.map((t) => ({
                          ...t,
                          playerIDs: memberships.includes(t.id)
                            ? t.playerIDs.includes(player.id)
                              ? t.playerIDs
                              : [...t.playerIDs, player.id]
                            : t.playerIDs.filter((id) => id !== player.id),
                        })),
                      })
                    }
                  />
                  <Button
                    variant="quiet"
                    title="Cancel"
                    disabled={busy}
                    onPress={() => setPlayer(null)}
                  />
                  {roster.players.some((p) => p.id === player.id) && (
                    <Button
                      variant="destructive"
                      title="Delete player"
                      disabled={busy}
                      onPress={() =>
                        Alert.alert(
                          "Delete player?",
                          "Past scorecards and career records remain intact.",
                          [
                            { text: "Cancel", style: "cancel" },
                            {
                              text: "Delete",
                              style: "destructive",
                              onPress: () =>
                                void save({
                                  ...roster,
                                  players: roster.players.filter(
                                    (p) => p.id !== player.id,
                                  ),
                                  teams: roster.teams.map((t) => ({
                                    ...t,
                                    playerIDs: t.playerIDs.filter(
                                      (id) => id !== player.id,
                                    ),
                                  })),
                                }),
                            },
                          ],
                        )
                      }
                    />
                  )}
                </Card>
              )}
              <Card title="Run leaders · standard cricket">
                {leaderboard(
                  "runs",
                  knownPlayers,
                  matches.map((m) => m.match),
                ).map((row, i) => (
                  <ListRow
                    key={row.player}
                    leading={<RankNumeral rank={i + 1} />}
                    title={knownPlayers.find((p) => p.id === row.player)?.name ?? ""}
                    accessibilityLabel={`${i + 1}. ${knownPlayers.find((p) => p.id === row.player)?.name}, ${row.value} runs`}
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
    <Text style={[t.type.number, { width: 32, textAlign: "center", color: t.color.textSecondary }]}>
      {rank}
    </Text>
  );
}

function RunsValue({ value }: { value: number }) {
  const t = useTheme();
  return <Text style={[t.type.number, { color: t.color.textPrimary }]}>{value}</Text>;
}
