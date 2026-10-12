import { it, expect, vi } from "vitest";
import { hydrateAnalysisSetup } from "./analysisResources";
const metadata = {
    durationSeconds: 30,
    width: 1080,
    height: 1920,
    fps: 30,
    fileSizeBytes: 500,
    hasVideoTrack: true,
    hasAudio: false,
  },
  capabilities = {
    available: true,
    platform: "android",
    measurements: ["POSE"],
    unavailable: [],
    live: false,
    reason: "test",
  };
it("ordinary imported videos load metadata and capabilities when both sidecars are absent", async () => {
  const ready = vi.fn();
  await hydrateAnalysisSetup(
    {
      metadata: async () => metadata,
      capabilities: async () => capabilities,
      source: async () => null,
      liveInfo: async () => null,
    },
    () => true,
    ready,
  );
  expect(ready).toHaveBeenCalledExactlyOnceWith({
    metadata,
    capabilities,
    source: null,
    liveInfo: null,
  });
});
it("discarded views never apply late metadata even when a live sidecar exists", async () => {
  const ready = vi.fn();
  await hydrateAnalysisSetup(
    {
      metadata: async () => metadata,
      capabilities: async () => capabilities,
      source: async () => null,
      liveInfo: async () => ({ calibrationSegments: [] }),
    },
    () => false,
    ready,
  );
  expect(ready).not.toHaveBeenCalled();
});
