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
  type Match,
  type MatchEvent,
  type Ball,
  type Dismissal,
} from "@crick-routes/core/src/scoring/match";
import {
  shotPlacement,
  shotRegions,
  strokeTypes,
  placedShots,
  shotZones,
  type ShotDistance,
} from "@crick-routes/core/src/scoring/shots";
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
const capitalised = (id: string) =>
  id.replace(/([A-Z])/g, " $1").replace(/^./, (c) => c.toUpperCase()).trim();
const options = (values: readonly string[]) =>
  values.map((id) => ({ id, name: capitalised(id) }));
export function CorrectionPanel({
  match,
  eventIndex,
  busy,
  onEvent,
}: {
  match: Match;
  eventIndex: number;
  busy: boolean;
  onEvent: (event: MatchEvent) => void;
}) {
  const d = deliveries(match).find((d) => d.eventIndex === eventIndex)!;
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
  const existingShot = d.ball.shot ? shotPlacement(d.ball.shot) : null;
  const [region, setRegion] = useState(
      existingShot
        ? (shotRegions.find(
            (r) =>
              r.lower <= existingShot.angleDeg &&
              existingShot.angleDeg < r.upper,
          )?.id ?? "thirdMan")
        : "",
    ),
    [distance, setDistance] = useState<ShotDistance>(
      existingShot?.distance ?? "inner",
    ),
    [stroke, setStroke] = useState(existingShot?.type ?? "drive");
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
      <Choices
        label="Shot region"
        values={[
          { id: "", name: "No placement" },
          ...shotRegions.map((r) => ({ id: r.id, name: r.title })),
        ]}
        selected={region}
        onSelect={setRegion}
      />
      {!!region && (
        <>
          <Choices
            label="Shot distance"
            values={options(["inner", "outer", "boundary"])}
            selected={distance}
            onSelect={(v) => setDistance(v as ShotDistance)}
          />
          <Choices
            label="Stroke"
            values={options(strokeTypes)}
            selected={stroke}
            onSelect={(v) => setStroke(v as typeof stroke)}
          />
        </>
      )}
      <Button
        variant="primary"
        title="Save correction"
        disabled={busy}
        onPress={() => {
          const r = shotRegions.find((r) => r.id === region);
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
            ...(r
              ? {
                  shot: {
                    angleDeg:
                      existingShot &&
                      shotRegions.find(
                        (v) =>
                          v.lower <= existingShot.angleDeg &&
                          existingShot.angleDeg < v.upper,
                      )?.id === r.id
                        ? existingShot.angleDeg
                        : r.centreAngle,
                    distance,
                    type: stroke,
                  },
                }
              : {}),
          };
          onEvent({
            type: "correction",
            edit: "ball",
            target: eventIndex,
            at: new Date().toISOString(),
            ball,
            ...(striker !== d.striker ? { striker } : {}),
            ...(bowler !== d.bowler ? { bowler } : {}),
            ...(newBatter ? { newBatter } : {}),
          });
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
  const zones = shotZones(placedShots(match));
  return (
    <>
      <Disclosure
        title="Advanced corrections and shot zones"
        expanded={expanded}
        onToggle={() => setExpanded(!expanded)}
      />
      {expanded && (
        <>
          <Card title="Shot zones">
            <Body>
              {zones.totalShots} placed shots · {zones.totalRuns} runs
            </Body>
            {zones.zones
              .filter((z) => z.shots)
              .map((z) => (
                <Body key={z.region.id}>
                  {z.region.title}: {z.runs} runs from {z.shots} shots
                </Body>
              ))}
          </Card>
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
                  innings: Number(innings) - 1,
                  overs: overs.split(",").map((v) => Number(v.trim()) - 1),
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
