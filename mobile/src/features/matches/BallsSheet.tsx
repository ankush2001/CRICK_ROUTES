import { useState } from "react";
import { Alert, Pressable, Text, View } from "react-native";
import { deliveries, type Delivery, type Match, type MatchEvent, type MatchState } from "@crick-routes/core/src/scoring/match";
import {
  shotPlacement as shotPlacementOf,
  shotRegion as shotRegionOf,
  strokeTypes,
  type ShotPlacement,
  type StrokeType,
} from "@crick-routes/core/src/scoring/shots";
import { Sheet } from "../../components/Sheet";
import { BallGlyph, describeBall } from "../../components/BallGlyph";
import { FieldMap, FieldSides } from "../../components/FieldMap";
import { placementWords } from "../../components/fieldGeometry";
import { strokeWords } from "../../components/wagonWheelText";
import { Body, Button, Card, Choices, ErrorText, MicroLabel } from "../../components/ui";
import { useTheme } from "../../design";
import { CorrectionPanel } from "./CorrectionPanel";
import { placementFor } from "./ShotSheet";
import { ballsByOver } from "./ballList";

/** What the ball list is showing: an innings (and an over to scroll to), or one ball. */
export type BallsView = { innings: number; over: number | null; edit: number | null };

/**
 * "Fearless fixes": the innings ball by ball, grouped by over with the ball glyphs. Tap a ball to
 * place its shot or correct it. A finished match opens read only; Edit asks once, because editing
 * it changes its stats. Corrections stay in history (the ball is marked Edited) and Undo/Redo
 * still work.
 */
export function BallsSheet({
  view,
  setView,
  match,
  state,
  name,
  hand,
  busy,
  revision,
  unlocked,
  onUnlock,
  onEvent,
  onEvents,
  onPlaceShot,
  error = "",
}: {
  view: BallsView | null;
  setView: (v: BallsView | null) => void;
  match: Match;
  state: MatchState;
  name: (id: string | null) => string;
  hand: (id: string | null) => string | null;
  busy: boolean;
  revision: number;
  /** A finished match has been unlocked for editing this time. */
  unlocked: boolean;
  onUnlock: () => void;
  onEvent: (e: MatchEvent) => void;
  onEvents: (list: MatchEvent[]) => void;
  onPlaceShot: (eventIndex: number, shot: ShotPlacement | null) => Promise<boolean>;
  /** The latest error, shown inside the sheet (the screen behind it is covered). */
  error?: string;
}) {
  const t = useTheme(),
    c = t.color;
  const finished = !!state.result,
    locked = finished && !unlocked;
  const editing = view?.edit != null ? (ballsOf(match).find((d) => d.eventIndex === view.edit) ?? null) : null;
  const innings = editing?.innings ?? view?.innings ?? 0;
  const groups = view ? ballsByOver(match, innings) : [];
  const askToEdit = () =>
    Alert.alert("Edit a finished match?", "Editing a finished match changes its stats.", [
      { text: "Cancel", style: "cancel" },
      { text: "Edit", onPress: onUnlock },
    ]);
  return (
    <Sheet
      visible={!!view}
      title={editing ? `Ball ${editing.label} · ${name(editing.striker)}` : `Innings ${innings + 1}, ball by ball`}
      onClose={() => setView(null)}
    >
      <ErrorText message={error} />
      {!!view && !editing && (
        <>
          {state.innings.length > 1 && (
            <Choices
              label="Innings"
              values={state.innings.map((_, i) => ({ id: String(i), name: `Innings ${i + 1}` }))}
              selected={String(innings)}
              onSelect={(v) => setView({ innings: Number(v), over: null, edit: null })}
            />
          )}
          <Body size="callout">
            {locked ? "Finished match: tap a ball to see it. Edit asks first." : "Tap a ball to place the shot or fix it."}
          </Body>
          {groups.length === 0 && <Body size="callout">No balls bowled yet.</Body>}
          {groups.map((g) => (
            <View
              key={g.over}
              testID={`balls.over.${g.over}`}
              style={{
                gap: t.space.xs,
                padding: t.space.s,
                borderRadius: t.radius.control,
                backgroundColor: view.over === g.over ? c.surfaceHigh : c.surface,
                borderWidth: view.over === g.over ? 2 : 1,
                borderColor: view.over === g.over ? c.accent : c.stroke,
              }}
            >
              <View
                accessible
                accessibilityRole="header"
                accessibilityLabel={`Over ${g.over}, ${name(g.bowler)}: ${g.runs} ${g.runs === 1 ? "run" : "runs"}${g.wickets ? `, ${g.wickets} ${g.wickets === 1 ? "wicket" : "wickets"}` : ""}`}
                style={{ flexDirection: "row", justifyContent: "space-between", gap: t.space.xs }}
              >
                <MicroLabel>{`Over ${g.over} · ${name(g.bowler)}`}</MicroLabel>
                <Text style={[t.type.caption, { color: c.textSecondary }]}>
                  {`${g.runs}${g.wickets ? `/${g.wickets}` : ""}`}
                </Text>
              </View>
              <View style={{ flexDirection: "row", flexWrap: "wrap", gap: t.space.xs }}>
                {g.balls.map((d) => (
                  <Pressable
                    key={d.eventIndex}
                    accessibilityRole="button"
                    accessibilityLabel={`Ball ${d.label}: ${describeBall(d.ball, d.isEdited).label}, ${name(d.striker)}`}
                    accessibilityHint={locked ? "Shows this ball" : "Opens this ball to place the shot or fix it"}
                    onPress={() => setView({ innings, over: g.over, edit: d.eventIndex })}
                    style={({ pressed }) => ({
                      minWidth: 48,
                      minHeight: 48,
                      alignItems: "center",
                      justifyContent: "center",
                      borderRadius: t.radius.chip,
                      opacity: pressed ? 0.6 : 1,
                    })}
                  >
                    <BallGlyph ball={d.ball} edited={d.isEdited} size={30} />
                  </Pressable>
                ))}
              </View>
            </View>
          ))}
        </>
      )}
      {!!editing && (
        <>
          <Button
            variant="quiet"
            icon="chevronLeft"
            title="All balls"
            onPress={() => setView({ innings: editing.innings, over: editing.over, edit: null })}
          />
          {locked ? (
            <Card micro={`Over ${editing.over}`} title={describeBall(editing.ball, editing.isEdited).label}>
              <Body>
                {`${name(editing.striker)} facing${editing.bowler ? `, ${name(editing.bowler)} bowling` : ""}${editing.ball.shot ? `. Went to ${placementWords(shotPlacementOf(editing.ball.shot))}` : ""}.`}
              </Body>
              <Button title="Edit" icon="undo" disabled={busy} onPress={askToEdit} />
            </Card>
          ) : (
            <>
              <ShotEditor
                key={`shot-${editing.eventIndex}-${revision}`}
                delivery={editing}
                hand={hand(editing.striker)}
                busy={busy}
                onSave={(shot) => onPlaceShot(editing.eventIndex, shot)}
              />
              <CorrectionPanel
                key={`${editing.eventIndex}-${revision}`}
                match={match}
                eventIndex={editing.eventIndex}
                busy={busy}
                onEvent={onEvent}
                onEvents={onEvents}
              />
            </>
          )}
        </>
      )}
    </Sheet>
  );
}

const ballsOf = (match: Match): Delivery[] => deliveries(match);

/**
 * Edit where a past ball went, without a correction (a placement never changes the score, so
 * the ball isn't marked Edited). Tap the field to set it; Clear removes it.
 */
function ShotEditor({
  delivery,
  hand,
  busy,
  onSave,
}: {
  delivery: ReturnType<typeof deliveries>[number];
  hand: string | null;
  busy: boolean;
  onSave: (shot: ShotPlacement | null) => Promise<boolean>;
}) {
  const t = useTheme();
  const ball = delivery.ball,
    current = ball.shot ? shotPlacementOf(ball.shot) : null,
    placeable = ball.extra !== "wide" && ball.wicket?.kind !== "retiredOut";
  const [stroke, setStroke] = useState<StrokeType | "auto">(current?.type ?? "auto");
  if (!placeable)
    return (
      <Card micro="Where did it go?">
        <Body size="callout">A wide or a retirement has no shot to place.</Body>
      </Card>
    );
  return (
    <Card micro="Where did it go?" title={current ? placementWords(current) : "Not placed"}>
      <Choices
        label="Stroke"
        values={[{ id: "auto", name: "Auto" }, ...strokeTypes.map((s) => ({ id: s, name: strokeWords[s] }))]}
        selected={stroke}
        onSelect={(v) => {
          setStroke(v as StrokeType | "auto");
          if (current)
            void onSave({ ...current, type: v === "auto" ? shotRegionOf(current.angleDeg).defaultShot : (v as StrokeType) });
        }}
        disabled={busy}
      />
      <FieldMap
        hand={hand}
        marker={current}
        disabled={busy}
        testID="shotEditor.field"
        onPlace={(at) => void onSave(placementFor({ boundary: !!ball.isBoundary }, at, stroke))}
      />
      <FieldSides hand={hand} />
      {!!current && (
        <Button title="Clear placement" icon="close" disabled={busy} onPress={() => void onSave(null)} />
      )}
      <Text style={[t.type.caption, { color: t.color.textSecondary }]}>
        Where it went never changes the score, so the ball is not marked as edited.
      </Text>
    </Card>
  );
}
