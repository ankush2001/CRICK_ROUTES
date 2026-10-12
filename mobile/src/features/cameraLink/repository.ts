import {
  cameraNames,
  rememberAnswer,
  type CameraModel,
  type SlowMotionAnswer,
  type CapturedClipInfo,
} from "@crick-routes/core/src/camera";
import type { SqlDriver } from "../../data/teamRepository";
export interface CameraSettings {
  answers: Partial<Record<CameraModel, SlowMotionAnswer>>;
  lookForClips: boolean;
  lastCheck: string | null;
}
export function cameraLinkRepository(db: SqlDriver) {
  const validModel = (camera: CameraModel) =>
    Object.hasOwn(cameraNames, camera);
  return {
    async initialize() {
      await db.run(
        "CREATE TABLE IF NOT EXISTS mobile_camera_settings(key TEXT PRIMARY KEY NOT NULL,value TEXT NOT NULL)",
      );
      await db.run(
        "CREATE TABLE IF NOT EXISTS mobile_camera_clips(sessionId TEXT PRIMARY KEY NOT NULL,payload TEXT NOT NULL)",
      );
    },
    async settings(): Promise<CameraSettings> {
      const rows = await db.all<{ key: string; value: string }>(
        "SELECT key,value FROM mobile_camera_settings",
      );
      const result: CameraSettings = {
        answers: {},
        lookForClips: false,
        lastCheck: null,
      };
      for (const row of rows) {
        if (row.key === "scan") {
          const data = JSON.parse(row.value);
          result.lookForClips = data.enabled === true;
          result.lastCheck =
            typeof data.lastCheck === "string" &&
            Number.isFinite(Date.parse(data.lastCheck))
              ? data.lastCheck
              : null;
        } else if (row.key.startsWith("answer:")) {
          const camera = row.key.slice(7) as CameraModel,
            answer = JSON.parse(row.value) as SlowMotionAnswer;
          if (validModel(camera) && ["1x", "4x", "8x"].includes(answer))
            result.answers[camera] = answer;
        }
      }
      return result;
    },
    async remember(camera: CameraModel, answer: SlowMotionAnswer) {
      if (!validModel(camera) || !["1x", "4x", "8x", "unsure"].includes(answer))
        throw new Error("Invalid camera answer.");
      if (!rememberAnswer({}, camera, answer)[camera]) return;
      await db.run(
        "INSERT INTO mobile_camera_settings(key,value) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value",
        `answer:${camera}`,
        JSON.stringify(answer),
      );
    },
    async forget(camera: CameraModel) {
      if (!validModel(camera)) throw new Error("Invalid camera.");
      await db.run(
        "DELETE FROM mobile_camera_settings WHERE key=?",
        `answer:${camera}`,
      );
    },
    async setScan(enabled: boolean, lastCheck: string | null) {
      if (lastCheck !== null && !Number.isFinite(Date.parse(lastCheck)))
        throw new Error("Invalid last camera check.");
      await db.run(
        "INSERT INTO mobile_camera_settings(key,value) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value",
        "scan",
        JSON.stringify({ enabled, lastCheck }),
      );
    },
    async clip(sessionId: string): Promise<CapturedClipInfo | null> {
      const [row] = await db.all<{ payload: string }>(
        "SELECT payload FROM mobile_camera_clips WHERE sessionId=?",
        sessionId,
      );
      return row ? JSON.parse(row.payload) : null;
    },
    async saveClip(sessionId: string, clip: CapturedClipInfo) {
      if (
        !sessionId ||
        !validModel(clip.camera) ||
        !["phone", "imported-file", "osmo-nano-import"].includes(clip.source) ||
        !["STANDARD", "WIDE", "UNKNOWN"].includes(clip.lensMode) ||
        !Number.isFinite(clip.captureRate.fileFPS) ||
        clip.captureRate.fileFPS <= 0 ||
        !Number.isFinite(clip.captureRate.factor) ||
        clip.captureRate.factor < 1 ||
        clip.captureRate.factor > 16
      )
        throw new Error("Invalid capture provenance.");
      await db.run(
        "INSERT INTO mobile_camera_clips(sessionId,payload) VALUES(?,?) ON CONFLICT(sessionId) DO UPDATE SET payload=excluded.payload",
        sessionId,
        JSON.stringify(clip),
      );
    },
    async removeClip(sessionId: string) {
      await db.run(
        "DELETE FROM mobile_camera_clips WHERE sessionId=?",
        sessionId,
      );
    },
  };
}
