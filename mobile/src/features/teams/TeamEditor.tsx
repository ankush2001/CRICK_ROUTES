import { useState } from "react";
import { Alert } from "react-native";
import type { ScoringPlayer, ScoringTeam } from "@crick-routes/core/src/scoring/types";
import { Body, Button, Chip, Choices, ErrorText, Field, Row, Toggle } from "../../components/ui";
import { juniorToggleCaption } from "../../data/privacy";
import { Sheet } from "../../components/Sheet";
import { playerErrors, suggestShortName, teamColours, teamErrors, type TeamErrors } from "./teamEditing";

/**
 * Team and player editors as sheets (Quinn, QA of #48): they open in view instead of three
 * screens down, focus moves into them, and Save sits in the pinned footer above the keyboard.
 * Each editor keeps its own draft, so typing re-renders only the sheet, not the whole roster
 * with its statistics (the cause of "Rohit Sharma" being saved as "R" on a slow phone).
 */
export function TeamEditorSheet({
  initial,
  isSaved,
  teams,
  players,
  busy,
  error,
  onSave,
  onDelete,
  onShare,
  onClose,
}: {
  initial: ScoringTeam;
  isSaved: boolean;
  teams: readonly ScoringTeam[];
  players: readonly ScoringPlayer[];
  busy: boolean;
  error: string;
  onSave: (team: ScoringTeam) => void;
  onDelete: (team: ScoringTeam) => void;
  onShare: (team: ScoringTeam) => void;
  onClose: () => void;
}) {
  const [team, setTeam] = useState(initial),
    [shortTouched, setShortTouched] = useState(isSaved),
    [errors, setErrors] = useState<TeamErrors>({});
  const save = () => {
    const found = teamErrors(team, teams);
    setErrors(found);
    if (!found.name && !found.shortName)
      onSave({ ...team, name: team.name.trim(), shortName: team.shortName.trim().toUpperCase() });
  };
  return (
    <Sheet
      visible
      title={isSaved ? "Edit team" : "New team"}
      onClose={onClose}
      footer={
        <>
          <ErrorText message={error} />
          <Button variant="primary" title="Save team" loading={busy} onPress={save} />
          <Button variant="quiet" title="Cancel" disabled={busy} onPress={onClose} />
        </>
      }
    >
      <Field
        label="Team name"
        value={team.name}
        autoFocus={!isSaved}
        autoCapitalize="words"
        returnKeyType="next"
        error={errors.name}
        onChangeText={(name) => {
          setTeam((t) => ({ ...t, name, shortName: shortTouched ? t.shortName : suggestShortName(name) }));
          if (errors.name) setErrors((e) => ({ ...e, name: undefined }));
        }}
        maxLength={80}
      />
      <Field
        label="Short name for the scoreboard"
        value={team.shortName}
        autoCapitalize="characters"
        error={errors.shortName}
        onChangeText={(shortName) => {
          setShortTouched(true);
          setTeam((t) => ({ ...t, shortName: shortName.toUpperCase() }));
          if (errors.shortName) setErrors((e) => ({ ...e, shortName: undefined }));
        }}
        maxLength={6}
      />
      <Choices
        label="Team colour"
        values={teamColours}
        selected={team.colorHex}
        onSelect={(colorHex) => setTeam((t) => ({ ...t, colorHex }))}
      />
      <Body size="callout">
        {players.length
          ? "Tap players in batting order. Tap again to take one out."
          : "No players yet. Add them under Players, then pick them here."}
      </Body>
      <Row>
        {players.map((p) => {
          const at = team.playerIDs.indexOf(p.id);
          return (
            <Chip
              key={p.id}
              title={at >= 0 ? `${at + 1}. ${p.name}` : p.name}
              accessibilityLabel={at >= 0 ? `${p.name}, batting ${at + 1}` : p.name}
              selected={at >= 0}
              onPress={() =>
                setTeam((t) => ({
                  ...t,
                  playerIDs: t.playerIDs.includes(p.id)
                    ? t.playerIDs.filter((id) => id !== p.id)
                    : [...t.playerIDs, p.id],
                }))
              }
            />
          );
        })}
      </Row>
      {isSaved && (
        <>
          <Button icon="share" title="Share this team" disabled={busy} onPress={() => onShare(team)} />
          <Button
            variant="destructive"
            title="Delete team"
            disabled={busy}
            onPress={() =>
              Alert.alert("Delete this team?", "Past matches keep their own copy of the team.", [
                { text: "Cancel", style: "cancel" },
                { text: "Delete", style: "destructive", onPress: () => onDelete(team) },
              ])
            }
          />
        </>
      )}
    </Sheet>
  );
}

const roleChoices = {
  role: [
    { id: "", name: "Not set" },
    { id: "batter", name: "Batter" },
    { id: "bowler", name: "Bowler" },
    { id: "allRounder", name: "All-rounder" },
    { id: "wicketKeeper", name: "Wicket-keeper" },
  ],
  battingHand: [
    { id: "", name: "Not set" },
    { id: "RIGHT", name: "Right-handed" },
    { id: "LEFT", name: "Left-handed" },
  ],
  bowlingStyle: [
    { id: "", name: "Not set" },
    { id: "pace", name: "Pace" },
    { id: "spin", name: "Spin" },
    { id: "none", name: "Doesn't bowl" },
  ],
} as const;

export function PlayerEditorSheet({
  initial,
  initialTeams,
  initialJunior = false,
  isSaved,
  teams,
  busy,
  error,
  onSave,
  onDelete,
  onClose,
}: {
  initial: ScoringPlayer;
  initialTeams: readonly string[];
  /** Whether this phone treats the player as a junior (initials on anything shared). */
  initialJunior?: boolean;
  isSaved: boolean;
  teams: readonly ScoringTeam[];
  busy: boolean;
  error: string;
  onSave: (player: ScoringPlayer, teamIds: string[], junior: boolean) => void;
  onDelete: (player: ScoringPlayer) => void;
  onClose: () => void;
}) {
  const [player, setPlayer] = useState(initial),
    [memberships, setMemberships] = useState<string[]>([...initialTeams]),
    [junior, setJunior] = useState(initialJunior),
    [nameError, setNameError] = useState<string | undefined>();
  const save = () => {
    const found = playerErrors(player).name;
    setNameError(found);
    if (!found) onSave({ ...player, name: player.name.trim() }, memberships, junior);
  };
  return (
    <Sheet
      visible
      title={isSaved ? "Edit player" : "New player"}
      onClose={onClose}
      footer={
        <>
          <ErrorText message={error} />
          <Button variant="primary" title="Save player" loading={busy} onPress={save} />
          <Button variant="quiet" title="Cancel" disabled={busy} onPress={onClose} />
        </>
      }
    >
      <Field
        label="Player name"
        value={player.name}
        autoFocus={!isSaved}
        autoCapitalize="words"
        textContentType="name"
        returnKeyType="done"
        error={nameError}
        onChangeText={(name) => {
          setPlayer((p) => ({ ...p, name }));
          if (nameError) setNameError(undefined);
        }}
        maxLength={120}
      />
      {(["role", "battingHand", "bowlingStyle"] as const).map((key) => (
        <Choices
          key={key}
          label={{ role: "Role", battingHand: "Batting hand", bowlingStyle: "Bowling style" }[key]}
          values={roleChoices[key]}
          selected={player[key] ?? ""}
          onSelect={(v) => setPlayer((p) => ({ ...p, [key]: v || undefined }))}
        />
      ))}
      {/* Panel #10: a junior is shown by initials outside this phone. */}
      <Toggle
        label="Junior (under 18)"
        caption={juniorToggleCaption}
        value={junior}
        disabled={busy}
        onValueChange={setJunior}
      />
      {teams.length > 0 && (
        <>
          <Body size="callout">Plays for</Body>
          <Row>
            {teams.map((t) => (
              <Chip
                key={t.id}
                title={t.name}
                selected={memberships.includes(t.id)}
                onPress={() =>
                  setMemberships((m) => (m.includes(t.id) ? m.filter((id) => id !== t.id) : [...m, t.id]))
                }
              />
            ))}
          </Row>
        </>
      )}
      {isSaved && (
        <Button
          variant="destructive"
          title="Delete player"
          disabled={busy}
          onPress={() =>
            Alert.alert("Delete this player?", "Past scorecards and career records stay as they are.", [
              { text: "Cancel", style: "cancel" },
              { text: "Delete", style: "destructive", onPress: () => onDelete(player) },
            ])
          }
        />
      )}
    </Sheet>
  );
}
