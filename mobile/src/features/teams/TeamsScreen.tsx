import { useCallback, useRef, useState } from "react";
import { Alert } from "react-native";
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
import {
  Screen,
  Card,
  Body,
  Button,
  Field,
  Choices,
  ErrorText,
} from "../../components/ui";
const uid = (prefix: string) =>
  `${prefix}_${Date.now()}_${Math.random().toString(36).slice(2, 8)}`;
const optionalChoices = (values: string[]) => [
  { id: "", name: "Not set" },
  ...values.map((id) => ({ id, name: id })),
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
    <Screen title="Teams & players">
      <Button
        title="Import shared team"
        onPress={() => router.push("/share")}
      />
      <ErrorText message={error} />
      {!!error && (
        <Button title="Reload saved roster" disabled={busy} onPress={refresh} />
      )}
      {!roster ? (
        <Body>Loading roster…</Body>
      ) : (
        <>
          {selected && stats ? (
            <>
              <Button title="Back to roster" onPress={() => setProfile(null)} />
              <Card title={selected.name}>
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
                <Body>
                  {stats.batting.matches} matches · {stats.batting.innings}{" "}
                  batting innings
                </Body>
                <Body>
                  {stats.batting.runs} runs · {stats.batting.balls} balls ·{" "}
                  {stats.batting.notOuts} not outs
                </Body>
                <Body>
                  Average {stats.batting.average?.toFixed(2) ?? "—"} · Strike
                  rate {stats.batting.strikeRate?.toFixed(1) ?? "—"}
                </Body>
                <Body>
                  Highest{" "}
                  {stats.batting.innings
                    ? `${stats.batting.highest}${stats.batting.highestNotOut ? "*" : ""}`
                    : "—"}{" "}
                  · {stats.batting.fours} fours · {stats.batting.sixes} sixes
                </Body>
                <Body>
                  {stats.bowling.wickets} wickets · Economy{" "}
                  {stats.bowling.economy?.toFixed(2) ?? "—"} · Best{" "}
                  {stats.bowling.bestWickets === null
                    ? "—"
                    : `${stats.bowling.bestWickets}/${stats.bowling.bestRuns}`}
                </Body>
                {stats.skippedMatchIds.length > 0 && (
                  <Body>
                    {stats.skippedMatchIds.length} unreadable matches excluded.
                  </Body>
                )}
                <Button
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
                {roster.teams.map((t) => (
                  <Button
                    key={t.id}
                    title={`${t.shortName} · ${t.name} · ${t.playerIDs.length} players`}
                    onPress={() => {
                      setTeam({ ...t, playerIDs: [...t.playerIDs] });
                      setPlayer(null);
                    }}
                  />
                ))}
                <Button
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
                  <Body>Select players in batting order.</Body>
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
                  <Button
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
                    title="Cancel"
                    onPress={() => setTeam(null)}
                    disabled={busy}
                  />
                  {roster.teams.some((t) => t.id === team.id) && (
                    <>
                      {" "}
                      <Button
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
                {roster.players.map((p) => (
                  <Button
                    key={p.id}
                    title={p.name}
                    onPress={() => {
                      setProfile(p.id);
                      setTeam(null);
                      setPlayer(null);
                    }}
                  />
                ))}
                <Button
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
                  <Body>Teams</Body>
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
                  <Button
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
                    title="Cancel"
                    disabled={busy}
                    onPress={() => setPlayer(null)}
                  />
                  {roster.players.some((p) => p.id === player.id) && (
                    <Button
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
                  <Button
                    key={row.player}
                    title={`${i + 1}. ${knownPlayers.find((p) => p.id === row.player)?.name} · ${row.value}`}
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
