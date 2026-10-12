import {
  dismissals,
  linkStatus,
  type DismissalLinkRecord,
} from "@crick-routes/core/src/scoring/dismissals";
import {
  usesHouseRules,
  type FormatFilter,
} from "@crick-routes/core/src/scoring/stats";
import type { Match } from "@crick-routes/core/src/scoring/types";
export function dismissalModel(
  playerId: string,
  matches: Match[],
  links: DismissalLinkRecord[],
  filter: FormatFilter,
) {
  const visible = matches.filter(
    (m) => filter === "all" || usesHouseRules(m) === (filter === "houseRules"),
  );
  const rows = visible
      .flatMap(dismissals)
      .filter((d) => d.batterID === playerId)
      .sort((a, b) => b.date.localeCompare(a.date)),
    counts = new Map<string, number>();
  for (const d of rows) counts.set(d.howOut, (counts.get(d.howOut) ?? 0) + 1);
  const removed = links
    .filter((r) => r.batterID === playerId)
    .flatMap((record) => {
      const match =
        matches.find((m) => m.config.id === record.key.matchID) ?? null;
      if (match && !visible.includes(match)) return [];
      const status = linkStatus(record, match);
      return status === "current" ? [] : [{ record, status }];
    });
  return {
    rows,
    counts: [...counts],
    total: rows.length,
    linkedCount: rows.filter((d) =>
      links.some(
        (l) =>
          l.key.matchID === d.key.matchID &&
          l.key.eventIndex === d.key.eventIndex &&
          l.batterID === d.batterID &&
          l.clips.length,
      ),
    ).length,
    removed,
  };
}
export const dismissalName = (kind: string) =>
  ({
    bowled: "Bowled",
    caughtBehind: "Caught behind",
    caught: "Caught",
    lbw: "LBW",
    stumped: "Stumped",
    runOut: "Run out",
    hitWicket: "Hit wicket",
    obstructingField: "Obstructing the field",
    retiredOut: "Retired out",
  })[kind] ?? kind;
