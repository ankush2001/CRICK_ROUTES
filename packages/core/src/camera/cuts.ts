export interface ClipSegment {
  start: number;
  end: number;
  deliveryIDs: string[];
}
export function planDeliveryCuts(
  deliveries: readonly {
    id: string;
    timing: {
      start: number;
      end: number;
      release?: number | null;
      bounce?: number | null;
      contact?: number | null;
    };
  }[],
  fileDuration: number,
  slowMotionFactor = 1,
) {
  if (
    !Number.isFinite(fileDuration) ||
    fileDuration < 0 ||
    !Number.isFinite(slowMotionFactor) ||
    slowMotionFactor < 1 ||
    slowMotionFactor > 16
  )
    throw new Error("Invalid clip duration or capture factor.");
  const f = slowMotionFactor,
    raw = deliveries
      .flatMap((d) => {
        const t = d.timing;
        if (
          ![
            t.start,
            t.end,
            ...[t.release, t.bounce, t.contact].filter((v) => v != null),
          ].every(Number.isFinite)
        )
          throw new Error("A delivery has invalid video timings.");
        let start = t.release != null ? t.release - f : t.start,
          end =
            t.release != null
              ? Math.max(
                  t.release + 2 * f,
                  ...[t.bounce, t.contact]
                    .filter((n): n is number => n != null)
                    .map((n) => n + 1.5 * f),
                )
              : t.end;
        start = Math.max(0, start);
        end = Math.min(fileDuration, end);
        return end > start ? [{ start, end, deliveryIDs: [d.id] }] : [];
      })
      .sort((a, b) => a.start - b.start);
  const segments: ClipSegment[] = [];
  for (const s of raw) {
    const last = segments.at(-1);
    if (last && s.start <= last.end + 0.25) {
      last.end = Math.max(last.end, s.end);
      last.deliveryIDs.push(...s.deliveryIDs);
    } else segments.push(s);
  }
  const keptSeconds = segments.reduce((n, s) => n + s.end - s.start, 0),
    keptFraction =
      fileDuration > 0 ? Math.min(1, keptSeconds / fileDuration) : 0;
  return {
    segments,
    originalSeconds: fileDuration,
    keptSeconds,
    keptFraction,
    estimatedSavedBytes: (bytes: number) =>
      Math.round(bytes * (1 - keptFraction)),
  };
}
