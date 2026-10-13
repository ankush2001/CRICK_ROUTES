import { CameraLinkPanel } from "../cameraLink/CameraLinkPanel";
import { auth } from "../../data/auth";
import { useCallback, useState, useRef } from "react";
import { Alert } from "react-native";
import { router, useFocusEffect } from "expo-router";
import { Directory, File, Paths } from "expo-file-system";
import { randomUUID } from "expo-crypto";
import {
  Screen,
  Card,
  Body,
  Button,
  Choices,
  ErrorText,
  Toggle,
} from "../../components/ui";
import { database } from "../../data/database";
import { saveVideoToPhotos, exportVideo } from "../../data/photoExport";
import type { Preferences } from "../../data/preferencesRepository";
import { deleteOwnedVideo } from "../../data/portableFiles";
export default function SettingsScreen() {
  const [settings, setSettings] = useState<Preferences | null>(null),
    [videos, setVideos] = useState<
      { uri: string; name: string; size: number; linked: boolean }[]
    >([]),
    [error, setError] = useState(""),
    [notice, setNotice] = useState(""),
    [busy, setBusy] = useState(false);
  const lock = useRef(false);
  const load = useCallback(async () => {
    const db = await database(),
      sessions = await db.sessions.list(),
      drafts = await db.videoDrafts.list(),
      folder = new Directory(Paths.document, "Videos");
    return {
      settings: await db.preferences.get(),
      videos: folder.exists
        ? folder
            .list()
            .filter(
              (f): f is File =>
                f instanceof File &&
                [".mp4", ".mov", ".m4v", ".webm"].includes(
                  f.extension.toLowerCase(),
                ),
            )
            .map((f) => ({
              uri: f.uri,
              name: sessions.find((s) => s.videoUri === f.uri)?.title ?? f.name,
              size: f.size,
              linked:
                sessions.some((s) => s.videoUri === f.uri) ||
                drafts.some((d) => d.videoUri === f.uri),
            }))
        : [],
    };
  }, []);
  useFocusEffect(
    useCallback(() => {
      let active = true;
      void load()
        .then((v) => {
          if (active) {
            setSettings(v.settings);
            setVideos(v.videos);
          }
        })
        .catch((e) => {
          if (active) setError(e.message);
        });
      return () => {
        active = false;
      };
    }, [load]),
  );
  async function run(work: () => Promise<void>) {
    if (lock.current) return;
    lock.current = true;
    setBusy(true);
    setError("");
    setNotice("");
    try {
      await work();
      const v = await load();
      setSettings(v.settings);
      setVideos(v.videos);
    } catch (e) {
      setError(e instanceof Error ? e.message : "Could not save settings.");
    } finally {
      lock.current = false;
      setBusy(false);
    }
  }
  return (
    <Screen title="Settings & videos">
      <Button variant="quiet" icon="chevronLeft" title="Back" onPress={() => router.back()} />
      <ErrorText message={error} />
      {!!notice && <Body>{notice}</Body>}
      {settings && (
        <Card title="Scoring">
          <Toggle
            label="Haptics"
            caption="A tap you can feel for a four, a six or a wicket"
            value={settings.haptics}
            disabled={busy}
            onValueChange={(haptics) =>
              void run(async () => {
                await (await database()).preferences.save({ ...settings, haptics });
              })
            }
          />
        </Card>
      )}
      {settings && (
        <Card title="New recordings">
          <Choices
            label="Default batting hand"
            values={[
              { id: "RIGHT", name: "Right-handed" },
              { id: "LEFT", name: "Left-handed" },
            ]}
            selected={settings.defaultHand}
            disabled={busy}
            onSelect={(v) =>
              void run(async () => {
                await (
                  await database()
                ).preferences.save({
                  ...settings,
                  defaultHand: v as "RIGHT" | "LEFT",
                });
              })
            }
          />
          <Toggle
            label="Also save new recordings to Photos"
            value={settings.autoSavePhotos}
            disabled={busy}
            onValueChange={(autoSavePhotos) =>
              void run(async () => {
                await (
                  await database()
                ).preferences.save({
                  ...settings,
                  autoSavePhotos,
                });
              })
            }
          />
          <Body>
            Off by default. When enabled, newly recorded videos take space in
            both this app and Photos. Videos imported from files are not copied
            to Photos automatically.
          </Body>
        </Card>
      )}
      <Card title="Videos on this phone">
        <Body>
          {videos.length} videos ·{" "}
          {(videos.reduce((n, v) => n + v.size, 0) / 1024 / 1024).toFixed(1)} MB
        </Body>
        <Body>
          App videos are excluded from device cloud backups. Deleting the app
          deletes these copies. Export videos or save to Photos to keep them
          elsewhere.
        </Body>
        {videos.map((v) => (
          <Card key={v.uri} title={v.name}>
            <Body>
              {(v.size / 1024 / 1024).toFixed(1)} MB
              {!v.linked ? " · Recovered recording without a session" : ""}
            </Body>
            <Button
              title="Save to Photos"
              disabled={busy}
              onPress={() =>
                void run(async () => {
                  await saveVideoToPhotos(v.uri);
                  setNotice("Video saved to Photos.");
                })
              }
            />
            <Button
              title="Export video"
              disabled={busy}
              onPress={() => void run(() => exportVideo(v.uri))}
            />
            {!v.linked && (
              <Button
                title="Recover for analysis"
                disabled={busy}
                onPress={() =>
                  void run(async () => {
                    await (
                      await database()
                    ).videoDrafts.add({
                      id: randomUUID(),
                      videoUri: v.uri,
                      createdAt: new Date().toISOString(),
                      ownerAccountId: (await auth.get()).currentId ?? undefined,
                    });
                    setNotice("Recovered video is available in Analysis.");
                  })
                }
              />
            )}
            <Button
              title="Delete app video"
              disabled={busy}
              onPress={() =>
                Alert.alert(
                  "Delete this app copy?",
                  "Saved analysis is kept. Copies exported to Photos or elsewhere are unchanged.",
                  [
                    { text: "Cancel", style: "cancel" },
                    {
                      text: "Delete",
                      style: "destructive",
                      onPress: () =>
                        void run(async () => {
                          const db = await database();
                          for (const s of await db.sessions.list())
                            if (s.videoUri === v.uri)
                              await db.sessions.save({
                                ...s,
                                videoUri: undefined,
                              });
                          for (const d of await db.videoDrafts.list())
                            if (d.videoUri === v.uri)
                              await db.videoDrafts.remove(d.id);
                          deleteOwnedVideo(v.uri);
                        }),
                    },
                  ],
                )
              }
            />
          </Card>
        ))}
      </Card>
      <CameraLinkPanel />
      <Card title="How to record">
        <Body>
          Use a stable tripod and good light. Keep the batter’s full body
          visible. For pitch calibration, film from behind the bowler with both
          sets of stumps visible. Confirm the camera’s slow-motion mode before
          choosing a timing factor.
        </Body>
        <Body>
          Movement metrics and ball estimates have different camera
          requirements. Review confidence, missing-measurement reasons and
          sample sizes. Example sessions use simulated data and do not measure
          your video.
        </Body>
      </Card>
      <Card title="Privacy & accuracy">
        <Body>
          Analysis runs on this phone. Cloud scoring and roster backups are
          optional; videos are never included in those uploads. Follow links
          expose only the public score fields you choose.
        </Body>
        <Body>
          Measurements are practice feedback. Accuracy needs validation against
          labelled footage; a numerical result is not a guarantee of precision.
        </Body>
      </Card>
    </Screen>
  );
}
