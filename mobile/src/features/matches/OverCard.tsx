import { ScrollView, Text, View } from "react-native";
import type { BowlerLine, Over } from "@crick-routes/core/src/scoring/types";
import { BallGlyph } from "../../components/BallGlyph";
import { Button, Chip, MicroLabel } from "../../components/ui";
import { useTheme } from "../../design";

const plural = (n: number, one: string, many = `${one}s`) => `${n} ${n === 1 ? one : many}`;

/** "Over 3 complete: 9 runs, 1 wicket. Bumrah 2-0-14-1. Next bowler: Shami." */
export function overSummary(over: Over, bowler: string, figures: BowlerLine | undefined, next: string | null): string {
  const parts = [`Over ${over.number} complete: ${plural(over.runs, "run")}${over.wickets ? `, ${plural(over.wickets, "wicket")}` : ""}.`];
  if (figures)
    parts.push(
      `${bowler} ${plural(Number(figures.oversText), "over")}, ${plural(figures.maidens, "maiden")}, ${plural(figures.runs, "run")}, ${plural(figures.wickets, "wicket")}.`,
    );
  parts.push(next ? `Next bowler: ${next}.` : "No bowler can bowl the next over under these rules.");
  return parts.join(" ");
}

/**
 * The end-of-over check (cycle 3): the over's balls, runs, wickets and the bowler's figures,
 * Looks right (one tap), Fix a ball, and the next bowler with the usual one preselected. It sits
 * above the keypad and never blocks scoring: the next key accepts it with the selected bowler.
 */
export function OverCard({
  over,
  bowlerName,
  figures,
  eligible,
  selected,
  name,
  busy,
  onSelect,
  onLooksRight,
  onFix,
  compact = false,
}: {
  over: Over;
  bowlerName: string;
  figures?: BowlerLine;
  /** Core's eligible bowlers: the over limit and no consecutive overs are already applied. */
  eligible: string[];
  selected: string | null;
  name: (id: string | null) => string;
  busy: boolean;
  onSelect: (id: string) => void;
  onLooksRight: () => void;
  onFix: () => void;
  /** Large text: no glyph row or footnote, so the card and the pad both fit. */
  compact?: boolean;
}) {
  const t = useTheme(),
    c = t.color;
  return (
    <View
      testID="overCard"
      style={{
        gap: t.space.xs,
        padding: t.space.s,
        borderRadius: t.radius.control,
        backgroundColor: c.surface,
        borderWidth: t.name === "sunlight" ? 2 : 1,
        borderColor: c.strokeStrong,
      }}
    >
      <View
        accessible
        accessibilityRole="header"
        accessibilityLabel={overSummary(over, bowlerName, figures, selected ? name(selected) : null)}
        style={{ gap: 4 }}
      >
        <View style={{ flexDirection: "row", justifyContent: "space-between", flexWrap: "wrap", gap: t.space.xs }}>
          <Text style={[t.type.headline, { color: c.textPrimary }]}>
            {`Over ${over.number} · ${over.runs}${over.wickets ? `/${over.wickets}` : ""}`}
          </Text>
          {!!figures && (
            <Text style={[t.type.number, { fontSize: 15, color: c.textSecondary }]}>
              {`${bowlerName} ${figures.oversText}-${figures.maidens}-${figures.runs}-${figures.wickets}`}
            </Text>
          )}
        </View>
        {!compact && <View style={{ flexDirection: "row", flexWrap: "wrap", gap: 6 }}>
          {over.balls.map((b, i) => (
            <BallGlyph key={i} ball={b} size={24} />
          ))}
        </View>}
      </View>
      <MicroLabel>Next bowler</MicroLabel>
      {eligible.length ? (
        <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: t.space.xs }}>
          {eligible.map((id) => (
            <Chip
              key={id}
              title={name(id)}
              accessibilityLabel={`Next bowler: ${name(id)}`}
              selected={selected === id}
              disabled={busy}
              onPress={() => onSelect(id)}
            />
          ))}
        </ScrollView>
      ) : (
        <Text style={[t.type.caption, { color: c.warning }]}>
          No bowler can bowl the next over under these rules. Check the overs-per-bowler limit.
        </Text>
      )}
      <View style={{ flexDirection: "row", gap: t.space.xs }}>
        <View style={{ flex: 1 }}>
          <Button title="Fix a ball" icon="list" disabled={busy} onPress={onFix} />
        </View>
        <View style={{ flex: 1 }}>
          <Button variant="primary" icon="check" title="Looks right" disabled={busy || !selected} onPress={onLooksRight} />
        </View>
      </View>
      {!compact && <Text style={[t.type.caption, { color: c.textTertiary }]}>Or just score the next ball.</Text>}
    </View>
  );
}
