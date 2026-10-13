import { evaluatePatterns } from "@crick-routes/core/src/analysis/patterns";
import type { AnalysisResult } from "@crick-routes/core/src/analysis";
import { dismissals } from "@crick-routes/core/src/scoring/dismissals";
import type { Match } from "@crick-routes/core/src/scoring/types";

/**
 * The Home "Nets ↔ middle" card (docs/UI_DIRECTION.md §4): a batter's latest net-session focus
 * next to how they've been getting out in scored matches. Real data only: simulated sessions
 * are ignored, and a missing half is reported as missing, never filled with an example.
 */
export interface NetsMiddle {
  batterId: string;
  batterName: string;
  nets: {
    sessionId: string;
    title: string;
    sampleSize: number;
    confidence: "HIGH" | "MEDIUM" | "LOW";
    evidence: number;
  } | null;
  /** The most common way out in the last 5 dismissals, and the latest one. */
  middle: { howOut: string; count: number; of: number; last: string } | null;
}

const howOutWords: Record<string, string> = {
  bowled: "bowled",
  caught: "caught",
  caughtBehind: "caught behind",
  lbw: "LBW",
  runOut: "run out",
  stumped: "stumped",
  hitWicket: "hit wicket",
  obstructingField: "obstructing the field",
};

export function netsMiddle(
  sessions: { id: string; batterId?: string; result: AnalysisResult }[],
  matches: Match[],
): NetsMiddle | null {
  const real = sessions
    .filter((s) => s.batterId && !s.result.engine.isSimulated)
    .sort((a, b) => b.result.createdAt.localeCompare(a.result.createdAt));
  const latest = real[0];
  if (!latest?.batterId) return null;
  const batterId = latest.batterId;
  const focus = evaluatePatterns(latest.result).find(
    (p) => p.status === "detected" && p.kind === "FOCUS_AREA",
  );
  const outs = matches
    .flatMap((m) => {
      try {
        return dismissals(m);
      } catch {
        return [];
      }
    })
    .filter((d) => d.batterID === batterId)
    .sort((a, b) => b.date.localeCompare(a.date))
    .slice(0, 5);
  let middle: NetsMiddle["middle"] = null;
  if (outs.length) {
    const counts = new Map<string, number>();
    for (const d of outs) counts.set(d.howOut, (counts.get(d.howOut) ?? 0) + 1);
    const [howOut, count] = [...counts].sort((a, b) => b[1] - a[1])[0]!;
    middle = {
      howOut: howOutWords[howOut] ?? howOut,
      count,
      of: outs.length,
      last: howOutWords[outs[0]!.howOut] ?? outs[0]!.howOut,
    };
  }
  const nets = focus
    ? {
        sessionId: latest.id,
        title: focus.title,
        sampleSize: focus.sampleSize,
        confidence: focus.confidence as "HIGH" | "MEDIUM" | "LOW",
        evidence: focus.evidenceIds.length,
      }
    : null;
  if (!nets && !middle) return null;
  const batterName =
    matches.flatMap((m) => m.players).find((p) => p.id === batterId)?.name ?? "Your batter";
  return { batterId, batterName, nets, middle };
}
