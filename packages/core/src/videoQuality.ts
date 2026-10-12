export interface VideoMetadata {
  durationSeconds: number;
  width: number;
  height: number;
  fps: number;
  fileSizeBytes: number;
  hasVideoTrack: boolean;
}
export interface QualityIssue {
  code: string;
  severity: "blocking" | "warning" | "info";
  message: string;
}
export function checkVideo(m: VideoMetadata): {
  canAnalyse: boolean;
  issues: QualityIssue[];
} {
  const issues: QualityIssue[] = [];
  const add = (
    code: string,
    severity: QualityIssue["severity"],
    message: string,
  ) => issues.push({ code, severity, message });
  if (
    ![m.durationSeconds, m.width, m.height, m.fps, m.fileSizeBytes].every(
      Number.isFinite,
    ) ||
    m.width <= 0 ||
    m.height <= 0 ||
    m.fileSizeBytes < 0 ||
    m.fps <= 0
  ) {
    add(
      "invalidMetadata",
      "blocking",
      "Video metadata could not be read reliably. Try another clip.",
    );
  } else if (!m.hasVideoTrack || m.durationSeconds <= 0) {
    add("noVideoTrack", "blocking", "No playable video track was found.");
  } else {
    if (m.durationSeconds < 20)
      add("tooShort", "blocking", "Choose a clip at least 20 seconds long.");
    if (m.durationSeconds > 5400)
      add("tooLong", "blocking", "Trim this clip to 90 minutes or less.");
    if (m.fps < 24) add("lowFPS", "blocking", "At least 24 fps is required.");
    else if (m.fps < 100)
      add(
        "standardFPS",
        "warning",
        "Fast-ball measurements may be limited at this frame rate.",
      );
    else
      add(
        "highFPS",
        "info",
        "High frame rate helps tracking; accuracy still depends on calibration and visibility.",
      );
    if (Math.min(m.width, m.height) < 720)
      add(
        "lowResolution",
        "warning",
        "Low resolution makes the ball harder to see.",
      );
    if (m.height > m.width)
      add("portrait", "info", "Keep the batter and stumps fully visible.");
  }
  const order = { blocking: 0, warning: 1, info: 2 };
  issues.sort((a, b) => order[a.severity] - order[b.severity]);
  return { canAnalyse: !issues.some((i) => i.severity === "blocking"), issues };
}
export function captureProfile(
  m: VideoMetadata,
  tripod: boolean,
): "HIGH_FPS" | "TRIPOD_NETS" | "HANDHELD" {
  return tripod ? (m.fps >= 100 ? "HIGH_FPS" : "TRIPOD_NETS") : "HANDHELD";
}
