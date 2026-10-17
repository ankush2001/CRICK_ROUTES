import { useState } from "react";
import { Pressable, Text, View } from "react-native";
import {
  Card,
  Body,
  Button,
  Field,
  NumberField,
  Choices,
  Disclosure,
  ErrorText,
  MicroLabel,
} from "../../components/ui";
import { useTheme, target } from "../../design";
import { dismissalWords, extraWords } from "./words";
import { fixChanges, fixSummary, type BallFacts } from "./fixWords";
import {
  deliveries,
  normalBall,
  replay,
  type Match,
  type MatchEvent,
  type Ball,
  type Dismissal,
} from "@crick-routes/core/src/scoring/match";
/** The scoring part of a ball, to tell whether a correction changes it (shot and type aside). */
const ballKey = (b: Ball) => {
  const n = normalBall(b);
  return JSON.stringify([n.batRuns, n.extra, n.extraRuns, n.isBoundary, n.wicket?.kind ?? null, n.wicket?.batter ?? null, n.wicket?.fielder ?? null]);
};
const extras = ["none", "wide", "noBall", "bye", "legBye"] as const;
const dismissals = [
  "none",
  "bowled",
  "caught",
  "lbw",
  "runOut",
  "stumped",
  "hitWicket",
  "retiredOut",
  "obstructingField",
];
/** Dismissals with a fielder worth naming (panel #7: "caught by"). */
const withFielder = ["caught", "runOut", "stumped"];

/**
 * A row of big tap targets in the keypad's style, one selected (panel #2: runs were typed, and
 * "2" became "23"). Never a text field, so the number pad never appears.
 */
function KeyChoices({
  label,
  values,
  selected,
  onSelect,
  disabled,
}: {
  label: string;
  values: readonly { id: string; name: string; spoken?: string }[];
  selected: string;
  onSelect: (id: string) => void;
  disabled?: boolean;
}) {
  const t = useTheme(),
    c = t.color;
  return (
    <View accessibilityRole="radiogroup" accessibilityLabel={label} style={{ gap: t.space.xs }}>
      <MicroLabel>{label}</MicroLabel>
      <View style={{ flexDirection: "row", flexWrap: "wrap", marginHorizontal: -3 }}>
        {values.map((v) => {
          const on = v.id === selected;
          return (
            <Pressable
              key={v.id}
              accessibilityRole="button"
              accessibilityLabel={`${label}: ${v.spoken ?? v.name}`}
              accessibilityState={{ selected: on, disabled }}
              disabled={disabled}
              onPress={() => onSelect(v.id)}
              style={{ padding: 3, minWidth: "25%", flexGrow: 1 }}
            >
              {({ pressed }) => (
                <View
                  style={{
                    minHeight: target.min,
                    paddingHorizontal: t.space.s,
                    alignItems: "center",
                    justifyContent: "center",
                    borderRadius: t.radius.control,
                    backgroundColor: on ? c.surfaceHigh : pressed ? c.surfaceHigh : c.surface,
                    borderWidth: on ? 2 : 1,
                    borderColor: on ? c.accent : c.strokeStrong,
                  }}
                >
                  <Text style={[t.type.headline, { color: c.textPrimary, textAlign: "center" }]}>{v.name}</Text>
                </View>
              )}
            </Pressable>
          );
        })}
      </View>
    </View>
  );
}

const nums = (from: number, to: number) =>
  Array.from({ length: to - from + 1 }, (_, i) => ({ id: String(from + i), name: String(from + i) }));

/**
 * Fix a ball (cycle 4, panel #2): runs, extras and the wicket as buttons; the striker and
 * bowler from the right side only; Save says exactly what changed, or that nothing did, inline.
 */
export function CorrectionPanel({
  match,
  eventIndex,
  busy,
  error = "",
  onSave,
  onSaved,
}: {
  match: Match;
  eventIndex: number;
  busy: boolean;
  /** The latest save error, shown right above Save; the form keeps what was entered. */
  error?: string;
  /** Saves the corrections; resolves true once saved. */
  onSave: (events: MatchEvent[]) => Promise<boolean>;
  /** After a successful save: "Ball 0.6 fixed: 2 → 3 runs". */
  onSaved: (summary: string) => void;
}) {
  const d = deliveries(match).find((d) => d.eventIndex === eventIndex)!;
  const inn = replay(match).innings[d.innings];
  const side = (teamId: string | undefined) => {
    const ids = match.teams.find((t) => t.id === teamId)?.playerIDs ?? [];
    return match.players.filter((p) => ids.includes(p.id));
  };
  const batting = side(inn?.battingTeam),
    bowling = side(inn?.bowlingTeam);
  const nameOf = (id: string | null) => match.players.find((p) => p.id === id)?.name ?? "—";
  const start = normalBall(d.ball);
  const [bowlerScope, setBowlerScope] = useState<"ball" | "over">("ball");
  const [runs, setRuns] = useState(String(start.batRuns ?? 0)),
    [extra, setExtra] = useState<string>(start.extra ?? "none"),
    [extraRuns, setExtraRuns] = useState(String(start.extraRuns ?? 0)),
    [boundary, setBoundary] = useState(!!start.isBoundary),
    [wicket, setWicket] = useState<string>(start.wicket?.kind ?? "none"),
    [batter, setBatter] = useState(start.wicket?.batter ?? d.striker),
    [fielder, setFielder] = useState(start.wicket?.fielder ?? ""),
    [striker, setStriker] = useState(d.striker),
    [bowler, setBowler] = useState(d.bowler ?? ""),
    [newBatter, setNewBatter] = useState(""),
    [note, setNote] = useState("");
  const crease = [d.striker, d.nonStriker].filter((p): p is string => !!p);
  const runsN = Number(runs);
  const ball: Ball = {
    batRuns: runsN,
    extra: extra === "none" ? null : (extra as Ball["extra"]),
    extraRuns: Number(extraRuns),
    isBoundary: (runsN === 4 || runsN === 6) && boundary,
    wicket:
      wicket === "none"
        ? null
        : { kind: wicket as Dismissal, batter, ...(fielder && withFielder.includes(wicket) ? { fielder } : {}) },
    ...(d.ball.wall ? { wall: d.ball.wall } : {}),
    // Where it went is kept (it's set below, with no correction); a wide can't have one.
    ...(d.ball.shot && extra !== "wide" ? { shot: d.ball.shot } : {}),
  };
  const wholeOver = bowlerScope === "over" && !!bowler && bowler !== d.bowler;
  const before: BallFacts = { ball: d.ball, striker: d.striker, bowler: d.bowler };
  const after: BallFacts = { ball, striker, bowler: bowler || d.bowler, newBatter: newBatter || null, wholeOver };
  const changes = fixChanges(before, after, nameOf);
  async function save() {
    if (!changes.length) {
      setNote("Nothing changed yet. Change something above, or close.");
      return;
    }
    setNote("");
    const at = new Date().toISOString();
    const ballChanged = striker !== d.striker || !!newBatter || ballKey(ball) !== ballKey(d.ball);
    const ballFix: MatchEvent = {
      type: "correction",
      edit: "ball",
      target: eventIndex,
      at,
      ball,
      ...(striker !== d.striker ? { striker } : {}),
      ...(bowler && bowler !== d.bowler && !wholeOver ? { bowler } : {}),
      ...(newBatter ? { newBatter } : {}),
    };
    // The whole over to another bowler is core's overBowler edit (1-based innings and over).
    const overFix: MatchEvent = { type: "correction", edit: "overBowler", innings: d.innings + 1, overs: [d.over], bowler, at };
    const events = wholeOver ? (ballChanged ? [ballFix, overFix] : [overFix]) : [ballFix];
    if (await onSave(events)) onSaved(fixSummary(d.label, changes));
  }
  const crossing = wicket === "runOut";
  return (
    <Card title={`Fix ball ${d.label}`}>
      <Body size="callout">Tap what really happened. The score updates everywhere.</Body>
      <KeyChoices label="Runs off the bat" values={nums(0, 7)} selected={runs} onSelect={setRuns} disabled={busy} />
      {(runsN === 4 || runsN === 6) && (
        <KeyChoices
          label={`The ${runsN}`}
          values={[
            { id: "yes", name: runsN === 4 ? "Four (boundary)" : "Six (boundary)" },
            { id: "no", name: "Ran them" },
          ]}
          selected={boundary ? "yes" : "no"}
          onSelect={(v) => setBoundary(v === "yes")}
          disabled={busy}
        />
      )}
      <KeyChoices
        label="Extra"
        values={extras.map((id) => ({ id, name: extraWords[id] }))}
        selected={extra}
        onSelect={setExtra}
        disabled={busy}
      />
      {extra !== "none" && (
        <KeyChoices
          label={extra === "bye" || extra === "legBye" ? "Byes run" : "Extra runs on top"}
          values={nums(0, 5)}
          selected={extraRuns}
          onSelect={setExtraRuns}
          disabled={busy}
        />
      )}
      <KeyChoices
        label="Wicket"
        values={dismissals.map((id) => ({ id, name: dismissalWords[id] ?? id }))}
        selected={wicket}
        onSelect={setWicket}
        disabled={busy}
      />
      {wicket !== "none" && (
        <>
          <Choices
            label={crossing ? "Who was run out" : "Batter out"}
            values={crease.map((id) => ({ id, name: nameOf(id) }))}
            selected={batter}
            onSelect={setBatter}
            disabled={busy}
          />
          {withFielder.includes(wicket) && (
            <Choices
              label={wicket === "caught" ? "Caught by (optional)" : wicket === "stumped" ? "Stumped by (optional)" : "Fielder (optional)"}
              values={[{ id: "", name: "Not recorded" }, ...bowling]}
              selected={fielder}
              onSelect={setFielder}
              disabled={busy}
            />
          )}
          {!start.wicket && (
            <Choices
              label="Who came in next"
              values={[{ id: "", name: "As scored" }, ...batting.filter((p) => !crease.includes(p.id))]}
              selected={newBatter}
              onSelect={setNewBatter}
              disabled={busy}
            />
          )}
        </>
      )}
      <Choices
        label="Facing this ball"
        values={crease.map((id) => ({ id, name: nameOf(id) }))}
        selected={striker}
        onSelect={setStriker}
        disabled={busy}
      />
      <Choices label="Bowler" values={bowling} selected={bowler} onSelect={setBowler} disabled={busy} />
      {!!bowler && bowler !== d.bowler && (
        <Choices
          label="Bowler change applies to"
          values={[
            { id: "ball", name: "This ball only" },
            { id: "over", name: `All of over ${d.over}` },
          ]}
          selected={bowlerScope}
          onSelect={(v) => setBowlerScope(v as "ball" | "over")}
          disabled={busy}
        />
      )}
      {!!changes.length && (
        <Body size="callout" tone="primary">{`Will change: ${changes.join("; ")}.`}</Body>
      )}
      {!!note && (
        <View accessibilityLiveRegion="polite" testID="fix.note">
          <Body size="callout" tone="warning">{note}</Body>
        </View>
      )}
      <ErrorText message={error} />
      <Button variant="primary" title="Save fix" icon="check" disabled={busy} onPress={() => void save()} />
    </Card>
  );
}
export function MatchCorrections({
  match,
  busy,
  onEvent,
}: {
  match: Match;
  busy: boolean;
  onEvent: (event: MatchEvent) => void;
}) {
  const [expanded, setExpanded] = useState(false);
  const [innings, setInnings] = useState("1"),
    [overs, setOvers] = useState("1"),
    [bowler, setBowler] = useState(""),
    [first, setFirst] = useState(""),
    [second, setSecond] = useState("");
  return (
    <>
      <Disclosure
        title="Advanced corrections"
        expanded={expanded}
        onToggle={() => setExpanded(!expanded)}
      />
      {expanded && (
        <>
          <Card title="Correct over bowler">
            <NumberField
              label="Innings number"
              value={innings}
              onChangeText={setInnings}
            />
            <Field
              label="Over numbers, separated by commas"
              keyboardType="numbers-and-punctuation"
              value={overs}
              onChangeText={setOvers}
            />
            <Choices
              label="Correct bowler"
              values={match.players}
              selected={bowler}
              onSelect={setBowler}
            />
            <Button
              title="Apply over correction"
              disabled={busy || !bowler}
              onPress={() =>
                onEvent({
                  type: "correction",
                  edit: "overBowler",
                  innings: Number(innings),
                  overs: overs.split(",").map((v) => Number(v.trim())),
                  bowler,
                  at: new Date().toISOString(),
                })
              }
            />
          </Card>
          <Card title="Correct player identity">
            <Body>
              Swap two player IDs across this match, including earlier
              deliveries.
            </Body>
            <Choices
              label="First player"
              values={match.players}
              selected={first}
              onSelect={setFirst}
            />
            <Choices
              label="Second player"
              values={match.players}
              selected={second}
              onSelect={setSecond}
            />
            <Button
              title="Swap player identities"
              disabled={busy || !first || !second || first === second}
              onPress={() =>
                onEvent({
                  type: "correction",
                  edit: "swapPlayers",
                  player: first,
                  with: second,
                  at: new Date().toISOString(),
                })
              }
            />
          </Card>
        </>
      )}
    </>
  );
}
