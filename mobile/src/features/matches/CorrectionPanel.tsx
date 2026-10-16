import { useState } from "react";
import {
  Card,
  Body,
  Button,
  Field,
  NumberField,
  Choices,
  Toggle,
  Disclosure,
} from "../../components/ui";
import { dismissalWords, extraWords, worded } from "./words";
import {
  deliveries,
  normalBall,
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
const extras = ["none", "wide", "noBall", "bye", "legBye"];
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
export function CorrectionPanel({
  match,
  eventIndex,
  busy,
  onEvent,
  onEvents,
}: {
  match: Match;
  eventIndex: number;
  busy: boolean;
  onEvent: (event: MatchEvent) => void;
  /** Saves several corrections at once (a ball fix and the over's bowler). */
  onEvents?: (events: MatchEvent[]) => void;
}) {
  const d = deliveries(match).find((d) => d.eventIndex === eventIndex)!;
  const [bowlerScope, setBowlerScope] = useState<"ball" | "over">("ball");
  const [runs, setRuns] = useState(String(d.ball.batRuns ?? 0)),
    [extra, setExtra] = useState(d.ball.extra ?? "none"),
    [extraRuns, setExtraRuns] = useState(String(d.ball.extraRuns ?? 0)),
    [boundary, setBoundary] = useState(d.ball.isBoundary ?? false),
    [wicket, setWicket] = useState(d.ball.wicket?.kind ?? "none"),
    [batter, setBatter] = useState(d.ball.wicket?.batter ?? d.striker),
    [fielder, setFielder] = useState(d.ball.wicket?.fielder ?? ""),
    [striker, setStriker] = useState(d.striker),
    [bowler, setBowler] = useState(d.bowler ?? ""),
    [newBatter, setNewBatter] = useState("");
  return (
    <Card title={`Correct ball ${d.label}`}>
      <Body>
        Edits replay the match. Invalid changes leave the saved score intact.
      </Body>
      <NumberField label="Corrected bat runs" value={runs} onChangeText={setRuns} />
      <NumberField
        label="Corrected additional extras"
        value={extraRuns}
        onChangeText={setExtraRuns}
      />
      <Choices
        label="Corrected extra"
        values={worded(extras, extraWords)}
        selected={extra}
        onSelect={setExtra}
      />
      <Toggle label="Boundary" value={boundary} onValueChange={setBoundary} />
      <Choices
        label="Corrected dismissal"
        values={worded(dismissals, dismissalWords)}
        selected={wicket}
        onSelect={setWicket}
      />
      {wicket !== "none" && (
        <>
          <Choices
            label="Dismissed batter"
            values={match.players}
            selected={batter}
            onSelect={setBatter}
          />
          <Choices
            label="Fielder"
            values={[{ id: "", name: "Unspecified" }, ...match.players]}
            selected={fielder}
            onSelect={setFielder}
          />
          <Choices
            label="New batter (if adding a wicket)"
            values={[
              { id: "", name: "Keep existing sequence" },
              ...match.players,
            ]}
            selected={newBatter}
            onSelect={setNewBatter}
          />
        </>
      )}
      <Choices
        label="Striker for this delivery"
        values={match.players}
        selected={striker}
        onSelect={setStriker}
      />
      <Choices
        label="Bowler for this delivery"
        values={match.players}
        selected={bowler}
        onSelect={setBowler}
      />
      {!!bowler && bowler !== d.bowler && (
        <Choices
          label="Bowler change applies to"
          values={[
            { id: "ball", name: "This ball only" },
            { id: "over", name: `All of over ${d.over}` },
          ]}
          selected={bowlerScope}
          onSelect={(v) => setBowlerScope(v as "ball" | "over")}
        />
      )}
      <Button
        variant="primary"
        title="Save correction"
        disabled={busy}
        onPress={() => {
          const wholeOver = bowlerScope === "over" && !!bowler && bowler !== d.bowler;
          const ball: Ball = {
            batRuns: Number(runs),
            extra: extra === "none" ? null : (extra as Ball["extra"]),
            extraRuns: Number(extraRuns),
            isBoundary: boundary,
            wicket:
              wicket === "none"
                ? null
                : {
                    kind: wicket as Dismissal,
                    batter,
                    ...(fielder ? { fielder } : {}),
                  },
            ...(d.ball.wall ? { wall: d.ball.wall } : {}),
            // Where it went is set above (no correction needed); a correction keeps it, except
            // on a wide, which can't have one.
            ...(d.ball.shot && extra !== "wide" ? { shot: d.ball.shot } : {}),
          };
          const at = new Date().toISOString();
          const ballFix: MatchEvent = {
            type: "correction",
            edit: "ball",
            target: eventIndex,
            at,
            ball,
            ...(striker !== d.striker ? { striker } : {}),
            ...(bowler !== d.bowler && !wholeOver ? { bowler } : {}),
            ...(newBatter ? { newBatter } : {}),
          };
          if (!wholeOver) return onEvent(ballFix);
          // The whole over to another bowler is core's overBowler edit (1-based innings and over).
          const overFix: MatchEvent = {
            type: "correction",
            edit: "overBowler",
            innings: d.innings + 1,
            overs: [d.over],
            bowler,
            at,
          };
          const ballChanged =
            striker !== d.striker || !!newBatter || ballKey(ball) !== ballKey(d.ball);
          if (ballChanged && onEvents) onEvents([ballFix, overFix]);
          else onEvent(overFix);
        }}
      />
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
