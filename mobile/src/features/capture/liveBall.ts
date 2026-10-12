import {
  measureBall,
  type BallPrepared,
  type BallRequest,
} from "@crick-routes/core/src/analysis/ballAnalysis";
import type { TrackedBall } from "@crick-routes/core/src/analysis/ballSpeed";
import type { LiveSpeedBall } from "@crick-routes/core/src/speedGun";
export interface LiveTrackEvent {
  track: TrackedBall;
  number: number;
  segment: number;
  publishedAt: number;
}
export function measuredLiveBall(
  event: LiveTrackEvent,
  prepared: BallPrepared,
  request: BallRequest,
): LiveSpeedBall {
  if ("skipped" in prepared)
    throw Error("This live camera has no usable calibration.");
  const track = event.track,
    width = prepared.calibration.camera.width,
    height = prepared.calibration.camera.height;
  if (
    !Number.isInteger(event.number) ||
    event.number < 1 ||
    !Number.isInteger(event.segment) ||
    event.segment < 0 ||
    !Number.isFinite(event.publishedAt) ||
    event.publishedAt < 0 ||
    !Array.isArray(track.points) ||
    track.points.length < 2 ||
    track.points.length > 2000 ||
    !Number.isInteger(track.extendedCount) ||
    track.extendedCount < 0 ||
    track.extendedCount > track.points.length ||
    !["notSeen", "outOfFrame", null].includes(track.noBounce)
  )
    throw Error("Invalid live track.");
  let previous = -1;
  for (const p of track.points) {
    if (
      ![p.time, p.u, p.v, p.contrast].every(Number.isFinite) ||
      p.time < 0 ||
      p.time <= previous ||
      p.time > event.publishedAt + 0.05 ||
      p.u < 0 ||
      p.u >= width ||
      p.v < 0 ||
      p.v >= height ||
      (p.diameter !== null && (!Number.isFinite(p.diameter) || p.diameter <= 0))
    )
      throw Error("Invalid live frame timing or geometry.");
    previous = p.time;
  }
  if (
    track.bounce &&
    !track.points.some(
      (p) =>
        p.time === track.bounce!.time &&
        p.u === track.bounce!.u &&
        p.v === track.bounce!.v,
    )
  )
    throw Error("Live bounce does not belong to this track.");
  const measured = measureBall(
      track,
      prepared.calibration,
      prepared.fps,
      request,
    ),
    speed = measured.speed;
  return {
    number: event.number,
    release: track.points[0].time,
    bounce: track.bounce?.time,
    speedKph: speed?.kph,
    speedLowKph: speed?.lowKph,
    speedHighKph: speed?.highKph,
    speedConfidence: speed?.confidence,
    speedGap: speed ? null : (measured.speedGap ?? "notMeasured"),
    publishedAt: event.publishedAt,
    segment: event.segment,
  };
}
