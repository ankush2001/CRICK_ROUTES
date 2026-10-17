import { useMemo } from "react";
import { router } from "expo-router";
import { replay } from "@crick-routes/core/src/scoring/match";
import type { ScoringPlayer, ScoringTeam } from "@crick-routes/core/src/scoring/types";
import type { StoredMatch } from "../../data/matchRepository";
import { Body, Button, Card, ListRow, Row } from "../../components/ui";
import { humanDate, plural } from "../../design";
import { teamMatches, topPerformers } from "./coachData";

const roleWords: Record<string, string> = {
  batter: "Batter",
  bowler: "Bowler",
  allRounder: "All-rounder",
  wicketKeeper: "Wicket-keeper",
};

/** How many recent matches the team view lists. */
export const recentLimit = 5;

function resultOf(row: StoredMatch): string {
  try {
    return replay(row.match).result ?? "Unfinished";
  } catch {
    return "Can't be read";
  }
}

/**
 * A team's own page (panel #7): squad, recent matches and top performers, with Edit inside.
 * Tapping a team row opens this instead of the edit form. Figures come from scored balls in the
 * team's saved matches, and say how many matches they come from.
 */
export function TeamView({
  team,
  players,
  matches,
  onBack,
  onEdit,
  onShare,
  onOpenPlayer,
}: {
  team: ScoringTeam;
  players: readonly ScoringPlayer[];
  matches: readonly StoredMatch[];
  onBack: () => void;
  onEdit: () => void;
  onShare: () => void;
  onOpenPlayer: (id: string) => void;
}) {
  const squad = team.playerIDs
    .map((id) => players.find((p) => p.id === id))
    .filter((p): p is ScoringPlayer => !!p);
  const played = useMemo(() => teamMatches(matches, team.id), [matches, team.id]);
  const top = useMemo(() => topPerformers(team, players, matches), [team, players, matches]);
  const from = `From ${plural(top.matches, "saved match", "saved matches")}, all formats.`;
  return (
    <>
      <Button variant="quiet" icon="chevronLeft" title="Back to teams" onPress={onBack} />
      <Card title={team.name} micro="Team" stripe={team.colorHex} focusOnMount>
        <Body>{`${team.shortName} · ${plural(squad.length, "player")} · ${plural(played.length, "match")}`}</Body>
        <Row testID="teamView.actions" stackWhenLarge gap={8}>
          <Button title="Edit team" onPress={onEdit} />
          <Button variant="secondary" icon="share" title="Share team" onPress={onShare} />
        </Row>
      </Card>
      <Card title="Squad">
        {!squad.length && <Body size="callout">No players in this team yet. Use Edit team to add them.</Body>}
        {squad.map((p) => (
          <ListRow
            key={p.id}
            icon="me"
            title={p.name}
            caption={p.role ? (roleWords[p.role] ?? p.role) : undefined}
            accessibilityHint="Opens their profile, with statistics and the wagon wheel"
            onPress={() => onOpenPlayer(p.id)}
          />
        ))}
      </Card>
      <Card title="Recent matches">
        {!played.length && <Body size="callout">No saved matches for this team yet.</Body>}
        {played.slice(0, recentLimit).map((row) => {
          const title = row.match.teams.map((x) => x.name).join(" v "),
            result = resultOf(row);
          return (
            <ListRow
              key={row.match.config.id}
              icon={result === "Unfinished" ? "ball" : "flag"}
              title={title}
              caption={`${humanDate(row.match.config.date)} · ${result}`}
              onPress={() => router.push({ pathname: "/matches", params: { matchId: row.match.config.id } })}
            />
          );
        })}
        {played.length > recentLimit && (
          <Body size="caption">{`Showing the latest ${recentLimit} of ${plural(played.length, "match")}.`}</Body>
        )}
      </Card>
      <Card title="Top performers">
        {!top.runs.length && !top.wickets.length ? (
          <Body size="callout">
            {top.matches
              ? `${from} No runs or wickets for this squad yet.`
              : "Save a match with this team to see its top run-scorers and wicket-takers."}
          </Body>
        ) : (
          <>
            <Body size="caption">{from}</Body>
            {top.runs.map((r, i) => (
              <ListRow
                key={`runs-${r.player.id}`}
                icon="ball"
                title={r.player.name}
                caption={`${i === 0 ? "Most runs" : "Runs"} · ${plural(r.value, "run")}`}
                onPress={() => onOpenPlayer(r.player.id)}
              />
            ))}
            {top.wickets.map((r, i) => (
              <ListRow
                key={`wickets-${r.player.id}`}
                icon="stumps"
                title={r.player.name}
                caption={`${i === 0 ? "Most wickets" : "Wickets"} · ${plural(r.value, "wicket")}`}
                onPress={() => onOpenPlayer(r.player.id)}
              />
            ))}
          </>
        )}
      </Card>
    </>
  );
}
