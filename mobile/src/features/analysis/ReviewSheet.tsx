import { useState } from "react";
import { View } from "react-native";
import type { Delivery, ReviewAction } from "@crick-routes/core/src/analysis";
import { Body, Button, Choices, Disclosure, NumberField, Row } from "../../components/ui";
import { Sheet } from "../../components/Sheet";
import { ConfidenceBadge } from "../../components/ConfidenceBadge";
import { singleLevel } from "../../components/confidence";
import { ContactMarker, contactKind, contactWords } from "../../components/ContactMarker";
import { reviewWords, words } from "./analysisWords";
import { MovementGapNote } from "./MovementGapNote";

const shots = [
  "LEAVE",
  "FORWARD_DEFENCE",
  "BACK_DEFENCE",
  "COVER_DRIVE",
  "STRAIGHT_DRIVE",
  "ON_DRIVE",
  "SQUARE_DRIVE",
  "BACK_FOOT_PUNCH",
  "CUT",
  "LATE_CUT",
  "PULL",
  "HOOK",
  "FLICK",
  "GLANCE",
  "SWEEP",
  "REVERSE_SWEEP",
  "LOFTED_DRIVE",
  "OTHER",
] as const;
const contacts = ["MIDDLED", "THICK_EDGE", "THIN_EDGE", "BEATEN", "PADS", "NO_CONTACT"] as const;

type ShotType = NonNullable<NonNullable<Delivery["shot"]>["type"]>["value"];
type Quality = NonNullable<NonNullable<Delivery["contact"]>["quality"]>["value"];

/**
 * Review one ball in a sheet: what was measured (each with its badge), then "Looks right",
 * "Not a delivery" or a correction. Previous/Next walk the balls (or the evidence reel).
 */
export function ReviewSheet({
  delivery: d,
  position,
  busy,
  simulated,
  review,
  onClose,
  onPrevious,
  onNext,
  onPlay,
}: {
  delivery: Delivery | null;
  /** "3 of 12" or "Evidence 2 of 6". */
  position: string;
  busy: boolean;
  simulated: boolean;
  review: (a: ReviewAction) => void;
  onClose: () => void;
  onPrevious?: () => void;
  onNext?: () => void;
  onPlay?: () => void;
}) {
  return (
    <Sheet
      visible={!!d}
      title={d ? `Ball ${d.index}` : "Ball"}
      onClose={onClose}
      footer={
        d ? (
          <>
            <Button
              variant="primary"
              icon="check"
              title="Looks right"
              disabled={busy}
              onPress={() => review({ type: "confirm" })}
            />
            <Row stackWhenLarge style={{ flexWrap: "nowrap" }}>
              <View style={{ flex: 1 }}>
                <Button icon="chevronLeft" title="Previous" disabled={!onPrevious} onPress={() => onPrevious?.()} />
              </View>
              <View style={{ flex: 1 }}>
                <Button title="Next" disabled={!onNext} onPress={() => onNext?.()} />
              </View>
            </Row>
          </>
        ) : null
      }
    >
      {d && <ReviewBody key={d.id} d={d} position={position} busy={busy} simulated={simulated} review={review} onPlay={onPlay} />}
    </Sheet>
  );
}

function ReviewBody({
  d,
  position,
  busy,
  simulated,
  review,
  onPlay,
}: {
  d: Delivery;
  position: string;
  busy: boolean;
  simulated: boolean;
  review: (a: ReviewAction) => void;
  onPlay?: () => void;
}) {
  const [fixing, setFixing] = useState(false),
    [shot, setShot] = useState(""),
    [quality, setQuality] = useState(""),
    [runs, setRuns] = useState("");
  const kind = contactKind(d.contact?.quality?.value);
  return (
    <>
      <Body size="caption">{`${position} · ${reviewWords[d.reviewState]}`}</Body>
      <View style={{ gap: 8 }}>
        <Body tone="primary" size="headline">
          {words(d.shot?.type?.value) || "Shot not measured"}
        </Body>
        {d.shot?.type && (
          <ConfidenceBadge level={singleLevel(d.shot.type.confidence)} simulated={simulated} />
        )}
      </View>
      <View style={{ gap: 8 }}>
        <Row>
          <ContactMarker kind={kind} size={18} />
          <Body tone="primary" size="headline">
            {contactWords[kind]}
          </Body>
        </Row>
        {d.contact?.quality && (
          <ConfidenceBadge level={singleLevel(d.contact.quality.confidence)} simulated={simulated} />
        )}
      </View>
      {d.ball?.lengthM && (
        <View style={{ gap: 8 }}>
          <Body tone="primary" size="headline">{`Length ${d.ball.lengthM.value.toFixed(1)} m · Beta`}</Body>
          <ConfidenceBadge level={singleLevel(d.ball.lengthM.confidence)} simulated={simulated} />
        </View>
      )}
      <MovementGapNote delivery={d} />
      {!!onPlay && <Button icon="play" title={`Play ball ${d.index}`} onPress={onPlay} />}
      <Button variant="destructive" title="Not a delivery" disabled={busy} onPress={() => review({ type: "reject" })} />
      <Disclosure title="Something's wrong? Correct it" expanded={fixing} onToggle={() => setFixing(!fixing)} />
      {fixing && (
        <>
          <Choices
            label="Shot"
            values={shots.map((id) => ({ id, name: words(id) }))}
            selected={shot}
            onSelect={setShot}
          />
          <Choices
            label="Contact"
            values={contacts.map((id) => ({ id, name: words(id) }))}
            selected={quality}
            onSelect={setQuality}
          />
          <NumberField label="Runs off this ball (optional)" value={runs} onChangeText={setRuns} maxLength={2} />
          <Button
            title="Save correction"
            disabled={busy || (!shot && !quality && runs === "")}
            onPress={() =>
              review({
                type: "correct",
                shotType: shot ? (shot as ShotType) : undefined,
                contactQuality: quality ? (quality as Quality) : undefined,
                runs: runs === "" ? undefined : Number(runs),
              })
            }
          />
        </>
      )}
    </>
  );
}
