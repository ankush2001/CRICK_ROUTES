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
import { Card, Body, Button, ErrorText, Toggle } from "../../components/ui";
import { database } from "../../data/database";
import {
  retainRecordedVideo,
  saveVideoSourceInfo,
} from "../../data/videoRepository";
import type { CameraSettings } from "./repository";
/**
 * What the clip scan reads from Photos, shown before the permission prompt. load() queries only
 * video metadata (file name, creation time, duration) for up to 200 videos created since
 * `lastCheck`, which starts at midnight on the day the scan is turned on. A video file is read
 * only when someone taps "Analyse this clip". Nothing here uploads anything.
 */
export const photosExplainer =
  "If you turn this on, the app asks for Photos access, then reads only the name, date and length of videos added since that day (up to 200 at a time) to spot camera clips. It all stays on this phone. A video opens only when you tap Analyse this clip.";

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
    <Card title="Action cameras" micro="Camera Link">
      <ErrorText message={error} />
      <Body size="callout">
        Filmed on a DJI, Osmo or GoPro? Record with the camera, then import the
        clip here. The app reads the original file&apos;s details.
      </Body>
      {/* Said before iOS asks for Photos access (panel #10), and true to load() below. */}
      <Body size="caption">{photosExplainer}</Body>
      <Toggle
        label="Look for new camera clips"
        caption="Checks Photos for new DJI, Osmo or GoPro clips when you open this screen. Asks for Photos access first."
        value={!!settings?.lookForClips}
        disabled={busy || !settings}
        onValueChange={(enabled) =>
          void act(async () => {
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
          <Body size="caption">
            {access === "denied"
              ? "Photos access is off, so new clips can't be found. You can still import a file."
              : "Checks up to 200 recent videos. Your Photos library isn't changed."}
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
          <Body tone="primary" size="headline">
            {card.title}
          </Body>
          <Body>
            {card.newest.fileName} · {card.newest.durationSeconds.toFixed(1)}{" "}
            seconds
          </Body>
          {onVideo ? (
            <Button
              variant="primary"
              icon="plus"
              title="Analyse this clip"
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
            variant="quiet"
            title="Not now"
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
      {!!Object.keys(settings?.answers ?? {}).length && (
        <Body size="caption">
          Slow-motion answers remembered per camera. Forget one to be asked again.
        </Body>
      )}
    </Card>
  );
}
