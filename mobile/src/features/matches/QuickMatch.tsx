import { useState } from "react";
import { Text, View } from "react-native";
import type { Match, ScoringPlayer, ScoringTeam } from "@crick-routes/core/src/scoring/types";
import { Body, Button, Card, Chip, Field, MicroLabel, NumberField, Row } from "../../components/ui";
import { Sheet } from "../../components/Sheet";
import { useTheme } from "../../design";

/**
 * Quick match (cycle 3): type or pick two teams, set the overs, start scoring. Players get
 * placeholder names ("ACE Player 3") to rename after the match.
 */
export function QuickMatchCard({
  teams,
  busy,
  onStart,
  onGuided,
}: {
  teams: readonly ScoringTeam[];
  busy: boolean;
  onStart: (input: { teamNames: [string, string]; overs: number; playersPerSide: number }) => void;
  onGuided: () => void;
}) {
  const t = useTheme();
  const [a, setA] = useState(""),
    [b, setB] = useState(""),
    [overs, setOvers] = useState("6"),
    [players, setPlayers] = useState("6");
  // A picked team fills the first empty name (the second once the first is set).
  const pick = (name: string) => (a.trim() ? setB(name) : setA(name));
  const ready = a.trim() && b.trim() && a.trim().toLowerCase() !== b.trim().toLowerCase();
  return (
    <Card micro="Quick match" title="Score now, name players later">
      <Field label="Team 1 name" value={a} onChangeText={setA} placeholder="e.g. Aces" maxLength={40} />
      <Field label="Team 2 name" value={b} onChangeText={setB} placeholder="e.g. Bees" maxLength={40} />
      {teams.length > 0 && (
        <View style={{ gap: t.space.xs }}>
          <MicroLabel>Or pick a saved team</MicroLabel>
          <Row>
            {teams.map((team) => (
              <Chip
                key={team.id}
                title={team.name}
                accessibilityLabel={`Use ${team.name}`}
                selected={[a, b].some((n) => n.trim().toLowerCase() === team.name.toLowerCase())}
                onPress={() => pick(team.name)}
              />
            ))}
          </Row>
        </View>
      )}
      <Row gap={12} style={{ alignItems: "flex-start" }}>
        <View style={{ flex: 1, minWidth: 140 }}>
          <NumberField label="Overs" value={overs} onChangeText={setOvers} />
        </View>
        <View style={{ flex: 1, minWidth: 140 }}>
          <NumberField label="Players a side" value={players} onChangeText={setPlayers} />
        </View>
      </Row>
      <Button
        variant="primary"
        icon="play"
        title={busy ? "Saving…" : "Start scoring"}
        disabled={busy || !ready}
        accessibilityHint="Unnamed players get names like ACE Player 3, to rename later"
        onPress={() => onStart({ teamNames: [a, b], overs: Number(overs), playersPerSide: Number(players) })}
      />
      <Button variant="quiet" title="Add players and the toss first (guided setup)" onPress={onGuided} />
    </Card>
  );
}

/** After the match: placeholders still to name, with one sheet to name them all. */
export function NamePlayersCard({
  match,
  unnamed,
  busy,
  onSave,
}: {
  match: Match;
  unnamed: readonly ScoringPlayer[];
  busy: boolean;
  onSave: (names: Record<string, string>) => Promise<boolean>;
}) {
  const t = useTheme();
  const [open, setOpen] = useState(false),
    [names, setNames] = useState<Record<string, string>>({});
  if (!unnamed.length) return null;
  const byTeam = match.teams
    .map((team) => ({ team, players: unnamed.filter((p) => team.playerIDs.includes(p.id)) }))
    .filter((g) => g.players.length);
  return (
    <>
      <Card micro="Name your players" title={`${unnamed.length} ${unnamed.length === 1 ? "player has" : "players have"} a placeholder name`}>
        <Body size="callout">Name them once: this match and every match they play show the new names.</Body>
        <Button variant="primary" icon="teams" title="Name players" disabled={busy} onPress={() => setOpen(true)} />
      </Card>
      <Sheet
        visible={open}
        title="Name your players"
        onClose={() => setOpen(false)}
        footer={
          <Button
            variant="primary"
            title="Save names"
            disabled={busy || !Object.values(names).some((n) => n.trim())}
            onPress={() =>
              void onSave(names).then((ok) => {
                if (ok) {
                  setOpen(false);
                  setNames({});
                }
              })
            }
          />
        }
      >
        <Body size="callout">Leave a name blank to keep the placeholder for now.</Body>
        {byTeam.map((g) => (
          <View key={g.team.id} style={{ gap: t.space.xs }}>
            <Text accessibilityRole="header" style={[t.type.headline, { color: t.color.textPrimary }]}>
              {g.team.name}
            </Text>
            {g.players.map((p) => (
              <Field
                key={p.id}
                label={p.name}
                placeholder="Name"
                maxLength={40}
                value={names[p.id] ?? ""}
                onChangeText={(v) => setNames((n) => ({ ...n, [p.id]: v }))}
              />
            ))}
          </View>
        ))}
      </Sheet>
    </>
  );
}
