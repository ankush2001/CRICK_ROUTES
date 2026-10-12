import { useFocusEffect } from "expo-router";
import * as Sharing from "expo-sharing";
import { File } from "expo-file-system";
import { exportDeliveryVideo } from "../../data/nativeAnalysisEngine";
import { useCallback, useRef, useState } from "react";
import { planDeliveryCuts } from "@crick-routes/core/src/camera";
import type { AnalysisResult } from "@crick-routes/core/src/analysis";
import { Card, Body, Button, ErrorText } from "../../components/ui";
import { shareJSON } from "../../data/portableFiles";
export function DeliveryCutPreview({
  result,
  durationSeconds,
  videoUri,
}: {
  result: AnalysisResult;
  durationSeconds: number;
  videoUri?: string;
}) {
  const [error, setError] = useState(""),
    [busy, setBusy] = useState(false);
  const active = useRef<AbortController | null>(null);
  useFocusEffect(useCallback(() => () => active.current?.abort(), []));
  const capture = result.input.capture,
    factor =
      capture?.recordedFps && capture.fileFps
        ? capture.recordedFps / capture.fileFps
        : 1;
  const plan = planDeliveryCuts(result.deliveries, durationSeconds, factor);
  return (
    <Card title="Delivery cut plan">
      <Body>
        {plan.segments.length} clip windows · {plan.keptSeconds.toFixed(1)} of{" "}
        {plan.originalSeconds.toFixed(1)} seconds retained. Windows use the
        video playback timeline and include real-time lead-in and follow-through
        around each delivery.
      </Body>
      {plan.segments.map((s, i) => (
        <Body key={i}>
          {i + 1}. {s.start.toFixed(2)}–{s.end.toFixed(2)} seconds ·{" "}
          {s.deliveryIDs.join(", ")}
        </Body>
      ))}
      <Body>
        Export a new video containing these delivery windows. The original
        recording stays intact.
      </Body>
      <ErrorText message={error} />
      {videoUri && (
        <Button
          title={
            busy
              ? "Exporting delivery video…"
              : "Export and share delivery video"
          }
          disabled={busy || !plan.segments.length}
          onPress={() => {
            if (active.current) return;
            const controller = new AbortController();
            active.current = controller;
            setBusy(true);
            setError("");
            void (async () => {
              let output: File | undefined;
              try {
                if (!(await Sharing.isAvailableAsync()))
                  throw Error("Sharing is unavailable on this device.");
                const result = await exportDeliveryVideo(
                  videoUri,
                  plan.segments,
                  controller.signal,
                );
                output = new File(result.uri);
                if (controller.signal.aborted)
                  throw Error("Video export cancelled.");
                await Sharing.shareAsync(output.uri, {
                  mimeType: "video/mp4",
                  UTI: "public.mpeg-4",
                });
              } catch (e) {
                setError(
                  e instanceof Error ? e.message : "Video export failed.",
                );
              } finally {
                if (output?.exists) output.delete();
                active.current = null;
                setBusy(false);
              }
            })();
          }}
        />
      )}
      {busy && (
        <Button
          title="Cancel video export"
          onPress={() => active.current?.abort()}
        />
      )}

      <Button
        title="Share cut windows (JSON)"
        disabled={!plan.segments.length}
        onPress={() => {
          void shareJSON("delivery-cut-plan", {
            schemaVersion: 1,
            timeBase: "fileSeconds",
            sessionId: result.sessionId,
            originalSeconds: plan.originalSeconds,
            keptSeconds: plan.keptSeconds,
            segments: plan.segments,
          }).catch((e) => setError(e.message));
        }}
      />
    </Card>
  );
}
