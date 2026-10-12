import { useCallback, useState } from "react";
import { useFocusEffect } from "expo-router";
import {
  Asset,
  AssetField,
  MediaType,
  Query,
  getPermissionsAsync,
  requestPermissionsAsync,
} from "expo-media-library";
import {
  cameraNames,
  initialLastCheck,
  importCard,
  type CameraModel,
  type CameraClipCandidate,
} from "@crick-routes/core/src/camera";
import { Card, Body, Button, ErrorText } from "../../components/ui";
import { database } from "../../data/database";
import {
  retainRecordedVideo,
  saveVideoSourceInfo,
} from "../../data/videoRepository";
import type { CameraSettings } from "./repository";
export function CameraLinkPanel({
  onVideo,
}: {
  onVideo?: (uri: string) => Promise<void>;
}) {
  const [settings, setSettings] = useState<CameraSettings | null>(null),
    [candidates, setCandidates] = useState<CameraClipCandidate[]>([]),
    [access, setAccess] = useState<"granted" | "denied" | "notAsked">(
      "notAsked",
    ),
    [busy, setBusy] = useState(false),
    [error, setError] = useState("");
  const load = useCallback(async () => {
    const next = await (await database()).cameraLink.settings();
    setSettings(next);
    if (!next.lookForClips || !next.lastCheck) {
      setCandidates([]);
      return;
    }
    const permission = await getPermissionsAsync(false, ["video"]);
    setAccess(permission.granted ? "granted" : "denied");
    if (!permission.granted) return;
    const assets = await new Query()
      .eq(AssetField.MEDIA_TYPE, MediaType.VIDEO)
      .gt(AssetField.CREATION_TIME, Date.parse(next.lastCheck))
      .orderBy({ key: AssetField.CREATION_TIME, ascending: false })
      .limit(200)
      .exeForMetadata();
    setCandidates(
      assets
        .filter((a) => a.filename && a.creationTime !== null)
        .map((a) => ({
          id: a.id,
          fileName: a.filename!,
          createdAt: new Date(a.creationTime!).toISOString(),
          durationSeconds: (a.duration ?? 0) / 1000,
        })),
    );
  }, []);
  useFocusEffect(
    useCallback(() => {
      void load().catch((e) => setError(e.message));
    }, [load]),
  );
  const card = settings
    ? importCard(candidates, settings.lastCheck, settings.lookForClips, access)
    : null;
  async function act(work: () => Promise<void>) {
    if (busy) return;
    setBusy(true);
    setError("");
    try {
      await work();
      await load();
    } catch (e) {
      setError(e instanceof Error ? e.message : "Camera import failed.");
    } finally {
      setBusy(false);
    }
  }
  return (
    <Card title="Camera Link">
      <ErrorText message={error} />
      <Body>
        Import DJI, Osmo and GoPro recordings. External cameras record with
        their own controls; this app recognises compatible filenames and uses
        the original video metadata.
      </Body>
      <Button
        title={
          settings?.lookForClips
            ? "Stop checking recent camera clips"
            : "Look for new camera clips in Photos"
        }
        disabled={busy || !settings}
        onPress={() =>
          void act(async () => {
            const enabled = !settings?.lookForClips;
            if (enabled) {
              const permission = await requestPermissionsAsync(false, [
                "video",
              ]);
              if (!permission.granted)
                throw new Error(
                  "Allow video-library access to check new camera clips. You can still import a file without this permission.",
                );
            }
            await (
              await database()
            ).cameraLink.setScan(
              enabled,
              enabled ? initialLastCheck(new Date()) : null,
            );
          })
        }
      />
      {settings?.lookForClips && (
        <>
          <Body>
            Checks up to 200 recent accessible videos when you open this screen.
            Original library files stay in place.{" "}
            {access === "denied" ? "Video-library access is unavailable." : ""}
          </Body>
          <Button
            title="Check now"
            disabled={busy}
            onPress={() => void act(load)}
          />
        </>
      )}
      {card && (
        <>
          <Body>{card.title}</Body>
          <Body>
            {card.newest.fileName} · {card.newest.durationSeconds.toFixed(1)}{" "}
            seconds
          </Body>
          {onVideo ? (
            <Button
              title="Import latest camera clip"
              disabled={busy}
              onPress={() =>
                void act(async () => {
                  const original = await new Asset(card.newest.id).getUri();
                  const uri = await retainRecordedVideo(original);
                  saveVideoSourceInfo(uri, {
                    source: "imported-file",
                    fileName: card.newest.fileName,
                  });
                  await onVideo(uri);
                  await (
                    await database()
                  ).cameraLink.setScan(true, card.lastCheck);
                })
              }
            />
          ) : (
            <Body>Open Analysis to import this clip.</Body>
          )}
          <Button
            title="Dismiss these clips"
            disabled={busy}
            onPress={() =>
              void act(async () => {
                await (
                  await database()
                ).cameraLink.setScan(true, card.lastCheck);
              })
            }
          />
        </>
      )}
      {settings &&
        Object.entries(settings.answers).map(([camera, answer]) => (
          <Button
            key={camera}
            title={`Forget ${cameraNames[camera as CameraModel]}: ${answer}`}
            disabled={busy}
            onPress={() =>
              void act(async () => {
                await (
                  await database()
                ).cameraLink.forget(camera as CameraModel);
              })
            }
          />
        ))}
      {!Object.keys(settings?.answers ?? {}).length && (
        <Body>No recording-speed answers remembered yet.</Body>
      )}
    </Card>
  );
}
