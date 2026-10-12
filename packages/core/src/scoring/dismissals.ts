import { deliveries, replay } from "./match";
import type { Match, Dismissal, Wicket } from "./types";
export interface DismissalKey {
  matchID: string;
  eventIndex: number;
}
export interface NetClipRef {
  sessionID: string;
  deliveryID?: string;
}
export interface DismissalLinkRecord {
  key: DismissalKey;
  batterID: string;
  kindWhenLinked: Dismissal;
  clips: NetClipRef[];
  updatedAt: string;
}
export const linkID = (r: Pick<DismissalLinkRecord, "key" | "batterID">) =>
  `${r.key.matchID}#${r.key.eventIndex}#${r.batterID}`;
export interface PlayerDismissal {
  key: DismissalKey;
  batterID: string;
  wicket: Wicket;
  howOut: Dismissal | "caughtBehind";
  bowler: string | null;
  label: string;
  score: string;
  matchTitle: string;
  date: string;
  isEdited: boolean;
}
export function dismissals(match: Match): PlayerDismissal[] {
  const state = replay(match);
  return deliveries(match).flatMap((d) => {
    const w = d.ball.wicket;
    if (!w || w.kind === "retiredOut") return [];
    const line = state.innings[d.innings]?.batting.find(
      (b) => b.player === w.batter,
    );
    return [
      {
        key: { matchID: match.config.id, eventIndex: d.eventIndex },
        batterID: w.batter,
        wicket: w,
        howOut:
          w.kind === "caught" &&
          match.players.find((p) => p.id === w.fielder)?.role === "wicketKeeper"
            ? "caughtBehind"
            : w.kind,
        bowler: d.bowler,
        label: d.label,
        score: line ? `${line.runs} (${line.balls})` : "—",
        matchTitle: match.teams.map((t) => t.shortName).join(" v "),
        date: match.config.date,
        isEdited: d.isEdited,
      },
    ];
  });
}
export function linkStatus(record: DismissalLinkRecord, match: Match | null) {
  if (!match) return "matchRemoved";
  const d = dismissals(match).find(
    (d) => d.key.eventIndex === record.key.eventIndex,
  );
  return !d
    ? "dismissalRemoved"
    : d.batterID !== record.batterID
      ? "batterChanged"
      : "current";
}
const clipID = (c: NetClipRef) => `${c.sessionID}/${c.deliveryID ?? ""}`;
export function mergeClips(
  current: NetClipRef[],
  shown: NetClipRef[],
  selected: NetClipRef[],
): NetClipRef[] {
  const visible = new Set(shown.map(clipID)),
    chosen = new Set(selected.map(clipID)),
    existing = new Set(current.map(clipID));
  return [
    ...current.filter((c) => chosen.has(clipID(c)) || !visible.has(clipID(c))),
    ...shown.filter((c) => chosen.has(clipID(c)) && !existing.has(clipID(c))),
  ];
}
