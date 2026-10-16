import { useCallback, useEffect, useRef, useState } from "react";
import { AppState, Linking, View } from "react-native";
import { CameraView, useCameraPermissions } from "expo-camera";
import { useFocusEffect } from "expo-router";
import { Card, Body, Button, ErrorText } from "../../components/ui";
import { retainRecordedVideo } from "../../data/videoRepository";
export function CapturePanel({
  onVideo,
}: {
  onVideo: (uri: string) => Promise<void>;
}) {
  const [permission, requestPermission] = useCameraPermissions(),
    [open, setOpen] = useState(false),
    [recording, setRecording] = useState(false),
    [ready, setReady] = useState(false),
    [error, setError] = useState(""),
    [pending, setPending] = useState<{ uri: string; retained: boolean } | null>(
      null,
    );
  const camera = useRef<CameraView>(null),
    lock = useRef(false),
    mounted = useRef(true);
  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);
  useFocusEffect(
    useCallback(
      () => () => {
        camera.current?.stopRecording();
        setOpen(false);
        setReady(false);
      },
      [],
    ),
  );
  useEffect(() => {
    const sub = AppState.addEventListener("change", (state) => {
      if (state !== "active") {
        camera.current?.stopRecording();
        setOpen(false);
        setReady(false);
      }
    });
    return () => sub.remove();
  }, []);
  async function save(uri: string, alreadyRetained = false) {
    setPending({ uri, retained: alreadyRetained });
    const retained = alreadyRetained ? uri : await retainRecordedVideo(uri);
    setPending({ uri: retained, retained: true });
    await onVideo(retained);
    setPending(null);
    setOpen(false);
  }
  async function record() {
    if (lock.current || !camera.current || !ready) return;
    lock.current = true;
    setError("");
    setRecording(true);
    try {
      const result = await camera.current.recordAsync({
        maxDuration: 5400,
        maxFileSize: 2 * 1024 * 1024 * 1024,
      });
      if (result?.uri) {
        if (mounted.current) await save(result.uri);
        else await retainRecordedVideo(result.uri);
      }
    } catch (e) {
      if (mounted.current)
        setError(e instanceof Error ? e.message : "Recording failed.");
    } finally {
      lock.current = false;
      if (mounted.current) setRecording(false);
    }
  }
  return (
    <Card title="Record with this phone">
      <Body size="callout">
        Records silent video. 240 fps and live speed aren’t connected to this
        camera yet, so for ball speed record in the Camera app’s Slo-mo and import it.
      </Body>
      <ErrorText message={error} />
      {pending && (
        <Button
          title="Retry saving recording"
          onPress={() => {
            if (lock.current) return;
            lock.current = true;
            void save(pending.uri, pending.retained)
              .catch((e) => setError(e.message))
              .finally(() => {
                lock.current = false;
              });
          }}
        />
      )}
      {!open ? (
        <Button
          variant="primary"
          icon="camera"
          title="Open camera"
          onPress={() => {
            void (async () => {
              const result = permission?.granted
                ? permission
                : await requestPermission();
              if (result.granted) {
                setOpen(true);
                setReady(false);
              } else
                setError(
                  "Camera permission is required to record. You can still import a video.",
                );
            })().catch((e) => setError(e.message));
          }}
        />
      ) : (
        <>
          <CameraView
            ref={camera}
            style={{ width: "100%", height: 250 }}
            mode="video"
            facing="back"
            mute
            videoQuality="1080p"
            videoStabilizationMode="off"
            onCameraReady={() => setReady(true)}
            onMountError={(e) => setError(e.message)}
          />
          <View>
            {recording ? (
              <Button
                variant="destructive"
                title="Stop and save recording"
                onPress={() => camera.current?.stopRecording()}
              />
            ) : (
              <Button
                variant="primary"
                title="Start recording"
                disabled={!ready || !!pending}
                onPress={() => void record()}
              />
            )}
          </View>
          <Button
            variant="quiet"
            title="Close camera"
            disabled={recording}
            onPress={() => setOpen(false)}
          />
        </>
      )}
      {permission && !permission.granted && !permission.canAskAgain && (
        <Button
          title="Open camera permission settings"
          onPress={() => void Linking.openSettings()}
        />
      )}
    </Card>
  );
}
