import type {
  Capabilities,
  VideoMetadata,
  AnalysisRequest,
} from "../../data/analysisEngine";
import type { VideoSourceInfo } from "../../data/videoRepository";
export interface SetupResources {
  metadata: VideoMetadata;
  capabilities: Capabilities;
  source: VideoSourceInfo | null;
  liveInfo: {
    calibrationSegments: NonNullable<AnalysisRequest["calibrationSegments"]>;
  } | null;
}
export async function hydrateAnalysisSetup(
  loaders: {
    metadata: () => Promise<VideoMetadata>;
    capabilities: () => Promise<Capabilities>;
    source: () => Promise<VideoSourceInfo | null>;
    liveInfo: () => Promise<SetupResources["liveInfo"]>;
  },
  isActive: () => boolean,
  onReady: (resources: SetupResources) => void,
): Promise<void> {
  const [metadata, capabilities, source, liveInfo] = await Promise.all([
    loaders.metadata(),
    loaders.capabilities(),
    loaders.source(),
    loaders.liveInfo(),
  ]);
  if (isActive()) onReady({ metadata, capabilities, source, liveInfo });
}
