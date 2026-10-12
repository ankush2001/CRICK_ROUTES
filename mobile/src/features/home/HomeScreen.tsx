import { useCallback, useState } from "react";
import { router, useFocusEffect } from "expo-router";
import { replay } from "@crick-routes/core/src/scoring/match";
import { Screen, Card, Body, Button, ErrorText } from "../../components/ui";
import { database } from "../../data/database";
import type { StoredMatch } from "../../data/matchRepository";
export default function HomeScreen() {
  const [matches, setMatches] = useState<StoredMatch[]>([]),
    [error, setError] = useState(""),
    [counts, setCounts] = useState({ teams: 0, players: 0, sessions: 0 });
  useFocusEffect(
    useCallback(() => {
      let live = true;
      database()
        .then(async (db) => ({
          matches: await db.matches.list(),
          roster: await db.roster.get(),
          sessions: await db.sessions.list(),
        }))
        .then((v) => {
          if (live) {
            setMatches(v.matches);
            setCounts({
              teams: v.roster.teams.length,
              players: v.roster.players.length,
              sessions: v.sessions.length,
            });
            setError("");
          }
        })
        .catch((e) => {
          if (live) setError(e.message);
        });
      return () => {
        live = false;
      };
    }, []),
  );
  const active = matches.filter((m) => !replay(m.match).result);
  return (
    <Screen title="Crick Routes">
      <ErrorText message={error} />
      <Card title="Your next innings starts here">
        <Body>
          {counts.teams} teams · {counts.players} players · {matches.length}{" "}
          matches · {counts.sessions} analysis sessions
        </Body>
        <Button
          title="Score a match"
          onPress={() => router.navigate("/matches")}
        />
        <Button
          title="Practice analysis"
          onPress={() => router.navigate("/analysis")}
        />
      </Card>
      <Button
        title="Bowling speed & spells"
        onPress={() => router.push("/speed-gun")}
      />
      <Card title="Unfinished matches">
        {active.length ? (
          active.map((m) => {
            const inn = replay(m.match).innings.at(-1);
            return (
              <Button
                key={m.match.config.id}
                title={`${m.match.teams.map((t) => t.shortName).join(" v ")} · ${inn ? `${inn.runs}/${inn.wickets} (${inn.oversText})` : "Awaiting toss"}`}
                onPress={() =>
                  router.navigate({
                    pathname: "/matches",
                    params: { matchId: m.match.config.id },
                  })
                }
              />
            );
          })
        ) : (
          <Body>No unfinished matches on this phone.</Body>
        )}
      </Card>
      <Card title="Your squad">
        <Body>
          Set up your players once. Matches keep their own snapshots and build
          each player’s career record.
        </Body>
        <Button
          title="Manage teams & players"
          onPress={() => router.navigate("/teams")}
        />
      </Card>
      <Card title="Backups & progress">
        <Body>
          Keep a portable copy of your data and compare measurements across
          practice sessions.
        </Body>
        <Button title="Open Me" onPress={() => router.navigate("/me")} />
      </Card>
    </Screen>
  );
}
