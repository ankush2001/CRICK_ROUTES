import { useEffect, useMemo, useState } from "react";
import {
  cameraNames,
  recognizeCamera,
  resolveCaptureRate,
  classifyLens,
  captureSummary,
  lensNote,
  type CameraModel,
  type ClipFacts,
  type CapturedClipInfo,
  type LensMode,
  type SlowMotionAnswer,
} from "@crick-routes/core/src/camera";
import { Body, Choices, ErrorText } from "../../components/ui";
import { database } from "../../data/database";
import type { CameraSettings } from "./repository";
type Props = {
  facts: ClipFacts;
  sessionId: string;
  source: "phone" | "imported-file";
  disabled?: boolean;
  onResolved: (info: CapturedClipInfo | null) => void;
};
export function CameraImportReview({
  facts,
  sessionId,
  source,
  disabled,
  onResolved,
}: Props) {
  const [saved, setSaved] = useState<{
      settings: CameraSettings;
      clip: CapturedClipInfo | null;
    } | null>(null),
    [cameraOverride, setCamera] = useState<CameraModel | null>(null),
    [lensOverride, setLens] = useState<LensMode | null>(null),
    [answer, setAnswer] = useState<SlowMotionAnswer | null>(null),
    [error, setError] = useState("");
  useEffect(() => {
    let live = true;
    void database()
      .then(async (db) => ({
        settings: await db.cameraLink.settings(),
        clip: await db.cameraLink.clip(sessionId),
      }))
      .then((s) => {
        if (live) setSaved(s);
      })
      .catch((e) => {
        if (live) setError(e.message);
      });
    return () => {
      live = false;
    };
  }, [sessionId]);
  const recognized = useMemo(() => recognizeCamera(facts), [facts]),
    camera = cameraOverride ?? saved?.clip?.camera ?? recognized.model,
    lens =
      lensOverride ??
      (cameraOverride === null ? saved?.clip?.lensMode : null) ??
      classifyLens(facts, camera);
  const decision = useMemo(
    () => resolveCaptureRate(facts, camera, saved?.settings.answers[camera]),
    [facts, camera, saved],
  );
  const info = useMemo<CapturedClipInfo | null>(() => {
    if (!saved) return null;
    const old = cameraOverride === null ? saved.clip : null;
    const rate = answer
      ? {
          fileFPS: facts.fileFPS,
          factor: answer === "unsure" ? 1 : Number.parseInt(answer, 10),
        }
      : (old?.captureRate ??
        (decision.kind === "known"
          ? { fileFPS: decision.fileFPS, factor: decision.factor }
          : null));
    return rate
      ? {
          source:
            source === "phone"
              ? "phone"
              : camera === "dji.osmo-nano"
                ? "osmo-nano-import"
                : "imported-file",
          camera,
          fileName: facts.fileName,
          lensMode: lens,
          captureRate: rate,
          rateSource: answer
            ? "userAnswer"
            : (old?.rateSource ??
              (decision.kind === "known" ? decision.source : "file")),
        }
      : null;
  }, [saved, cameraOverride, answer, facts, decision, source, camera, lens]);
  useEffect(() => {
    onResolved(info);
  }, [info, onResolved]);
  const note = lensNote(camera, lens);
  return (
    <>
      <ErrorText message={error} />
      <Body tone="primary">
        {info
          ? captureSummary(info)
          : saved
            ? "Confirm this video’s recording speed before analysis."
            : "Reading saved camera settings…"}
      </Body>
      <Body size="caption">
        {`${source === "phone" ? "Recorded with this phone." : "Imported file."} ${
          recognized.evidence === "fileName"
            ? "Camera worked out from the file name."
            : recognized.evidence === "metadata"
              ? "Camera read from the video's details."
              : ""
        }`}
      </Body>
      <Choices
        label="Camera"
        values={Object.entries(cameraNames).map(([id, name]) => ({ id, name }))}
        selected={camera}
        disabled={disabled}
        onSelect={(v) => {
          setCamera(v as CameraModel);
          setLens(null);
          setAnswer(null);
        }}
      />
      <Choices
        label="Field of view used for this recording"
        values={[
          { id: "STANDARD", name: "Standard / Dewarp" },
          { id: "WIDE", name: "Wide / fisheye" },
          { id: "UNKNOWN", name: "Not sure" },
        ]}
        selected={lens}
        disabled={disabled}
        onSelect={(v) => setLens(v as LensMode)}
      />
      {!!note && (
        <Body tone="warning" size="callout">
          {note}
        </Body>
      )}
      <Choices
        label={
          decision.kind === "ask"
            ? "Was slow motion enabled on this camera?"
            : "Confirm recording speed"
        }
        values={[
          { id: "1x", name: "Normal" },
          { id: "4x", name: "4× slow motion" },
          { id: "8x", name: "8× slow motion" },
          { id: "unsure", name: "Not sure (use normal)" },
        ]}
        selected={answer ?? (info ? `${info.captureRate.factor}x` : "")}
        disabled={disabled || !saved}
        onSelect={(v) => {
          const next = v as SlowMotionAnswer;
          setAnswer(next);
          void database()
            .then((db) => db.cameraLink.remember(camera, next))
            .catch((e) => setError(e.message));
        }}
      />
      <Body size="caption">
        {`The file plays at ${facts.fileFPS.toFixed(2)} fps. Slow motion changes the real frame rate, and so the speeds. “Not sure” uses normal speed and isn't remembered.`}
      </Body>
      {info?.rateSource === "remembered" && (
        <Body size="caption">
          {`Using your last answer for ${cameraNames[camera]}. Change it if this clip was filmed differently.`}
        </Body>
      )}
    </>
  );
}
