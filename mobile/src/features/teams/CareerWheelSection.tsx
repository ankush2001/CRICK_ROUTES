import { useMemo } from "react";
import { Text, View } from "react-native";
import type { Match, ScoringPlayer } from "@crick-routes/core/src/scoring/types";
import type { FormatFilter } from "@crick-routes/core/src/scoring/stats";
import { WagonWheel } from "../../components/WagonWheel";
import { Body, wholeWords } from "../../components/ui";
import { plural, useTheme } from "../../design";
import { careerWheel } from "./coachData";

export const formatWords: Record<FormatFilter, string> = {
  standard: "Standard cricket",
  houseRules: "House rules",
  all: "All formats",
};

/**
 * The career wagon wheel on the player profile (panel #7). It follows the profile's format
 * choice, so the wheel and the numbers above it always come from the same matches. Only balls
 * with a recorded direction are drawn, and the count says how many that is.
 */
export function CareerWheelSection({
  player,
  matches,
  filter,
}: {
  player: ScoringPlayer;
  matches: readonly Match[];
  filter: FormatFilter;
}) {
  const t = useTheme();
  const wheel = useMemo(() => careerWheel(matches, player.id, filter), [matches, player.id, filter]);
  const runs = wheel.shots.reduce((sum, s) => sum + s.runs, 0);
  const count = plural(wheel.shots.length, "shot");
  return (
    <View testID="careerWheel" style={{ gap: t.space.s }}>
      <Text {...wholeWords} accessibilityRole="header" style={[t.type.headline, { color: t.color.textPrimary }]}>
        Career wagon wheel
      </Text>
      {wheel.shots.length ? (
        <>
          <Body size="callout">
            {`${formatWords[filter]} · ${plural(runs, "run")} from ${count} with a direction, in ${plural(wheel.matches, "match")}.`}
          </Body>
          <WagonWheel title={`${player.name}, career`} shots={wheel.shots} hand={player.battingHand ?? null} />
          <Body size="caption" tone="tertiary">
            Balls scored without a direction aren&apos;t drawn.
          </Body>
        </>
      ) : (
        <View accessible style={{ gap: t.space.xs }}>
          <Body tone="primary" size="callout">
            No shots with a direction yet
          </Body>
          <Body size="caption">
            {`${formatWords[filter]}. While scoring, tap where the ball went after a run or a boundary, and it shows here.`}
          </Body>
        </View>
      )}
      {wheel.skippedMatchIds.length > 0 && (
        <Body size="caption">{`${plural(wheel.skippedMatchIds.length, "unreadable match", "unreadable matches")} left out.`}</Body>
      )}
    </View>
  );
}
