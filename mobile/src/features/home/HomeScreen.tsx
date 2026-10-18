import React, { useCallback, useState } from "react";
import { Pressable, Text, View } from "react-native";
import { router, useFocusEffect } from "expo-router";
import { replay } from "@crick-routes/core/src/scoring/match";
import {
  Screen,
  Card,
  Body,
  Button,
  ErrorText,
  IconButton,
  ListRow,
  SectionHeader,
  EmptyState,
  Tag,
  Row,
  MicroLabel,
  wholeWords,
} from "../../components/ui";
import { BallGlyph } from "../../components/BallGlyph";
import { ConfidenceBadge } from "../../components/ConfidenceBadge";
import type { ConfidenceLevel } from "../../components/confidence";
import { netsMiddle, type NetsMiddle } from "./netsMiddle";
import { PractiseSection } from "../practice/PractiseSection";
import { Icon, type IconName } from "../../components/Icon";
import { spokenOvers, spokenScore } from "../../components/a11y";
import { useTheme, withAlpha, humanDate, plural, sessionTitle } from "../../design";
import { database } from "../../data/database";
import type { StoredMatch } from "../../data/matchRepository";
import type { Session } from "../../data/sessionRepository";

export function greeting(hour: number) {
  return hour >= 5 && hour < 12
    ? "Good morning"
    : hour >= 12 && hour < 17
      ? "Good afternoon"
      : "Good evening";
}

const statusWords: Record<string, string> = {
  UPLOADED: "Saving didn't finish",
  QUEUED: "Analysis didn't finish",
  PROCESSING: "Analysis didn't finish",
  FAILED: "Analysis failed",
  INSUFFICIENT_DATA: "Too few balls to analyse",
  LOW_CONFIDENCE: "Low confidence",
  PARTIALLY_ANALYZED: "Partly analysed",
};

const shortDate = (iso: string) => humanDate(iso);

export default function HomeScreen() {
  const t = useTheme();
  const [matches, setMatches] = useState<StoredMatch[]>([]),
    [sessions, setSessions] = useState<Session[]>([]),
    [error, setError] = useState(""),
    [loaded, setLoaded] = useState(false),
    [teamCount, setTeamCount] = useState<number | null>(null);
  useFocusEffect(
    useCallback(() => {
      let live = true;
      database()
        .then(async (db) => ({
          matches: await db.matches.list(),
          sessions: await db.sessions.list(),
          // Only used to offer the guided first match; Home works without it.
          teams: await Promise.resolve(db.roster?.get())
            .then((r) => r?.teams.length ?? null)
            .catch(() => null),
        }))
        .then((v) => {
          if (live) {
            setMatches(v.matches);
            setSessions(v.sessions);
            setTeamCount(v.teams);
            setError("");
          }
        })
        .catch((e) => {
          if (live) setError(e.message);
        })
        .finally(() => {
          if (live) setLoaded(true);
        });
      return () => {
        live = false;
      };
    }, []),
  );
  // Each unfinished match once, even if storage returns it twice (panel #6).
  const active = [...new Map(matches.map((m) => [m.match.config.id, m])).values()].filter(
    (m) => !replay(m.match).result,
  );
  const link = netsMiddle(
    sessions,
    matches.map((m) => m.match),
  );
  // With no live match, the tile for whatever the player did last is the primary action.
  const lastMatch = matches.map((m) => m.match.config.date).sort().at(-1) ?? "",
    lastSession = sessions.map((s) => s.result.createdAt).sort().at(-1) ?? "",
    firstRun = teamCount !== null && teamCount < 2 && !matches.length,
    primaryTile: "score" | "nets" | null = active.length || firstRun
      ? null
      : lastSession > lastMatch
        ? "nets"
        : "score";
  return (
    <Screen
      title="Your cricket"
      eyebrow={greeting(new Date().getHours())}
      trailing={
        <IconButton icon="settings" text="Settings" label="Settings" onPress={() => router.push("/settings")} />
      }
    >
      <ErrorText message={error} />
      {active.map((m, i) => (
        <LiveMatchCard key={m.match.config.id} stored={m} primary={i === 0} />
      ))}
      {firstRun && (
        <Card micro="Start here" title="Set up your first match">
          <Body size="callout">
            Two team names and how many overs, then you&apos;re at the toss. Player names can wait.
          </Body>
          <Button
            variant="primary"
            icon="play"
            title="Set up your first match"
            onPress={() => router.push("/first-match")}
          />
        </Card>
      )}
      <PractiseSection />
      {link && <NetsMiddleCard link={link} />}
      <Row testID="home.tiles" gap={t.space.s} stackWhenLarge style={{ flexWrap: "nowrap", alignItems: "stretch" }}>
        <Tile
          icon="matches"
          title="Score a match"
          caption="Ball by ball, one thumb"
          primary={primaryTile === "score"}
          onPress={() => router.navigate("/matches")}
        />
        <Tile
          icon="analysis"
          title="Record nets"
          caption="Analyse your batting"
          primary={primaryTile === "nets"}
          onPress={() => router.navigate("/analysis")}
        />
      </Row>
      <SectionHeader
        title="Recent sessions"
        trailing={sessions.length ? `${sessions.length} on this phone` : undefined}
      />
      {sessions.length ? (
        <View style={{ gap: t.space.xs }}>
          {sessions.slice(0, 4).map((s) => (
            <SessionRow key={s.id} session={s} />
          ))}
          {sessions.length > 4 && (
            <Button
              variant="quiet"
              title="All sessions"
              icon="list"
              onPress={() => router.navigate("/analysis")}
            />
          )}
        </View>
      ) : loaded ? (
        <EmptyState
          title="No net sessions yet"
          message="Set the phone up side-on or behind the bowler, record a few balls and they'll show here."
        />
      ) : null}
      <SectionHeader title="Tools" />
      <ListRow
        icon="speed"
        title="Bowling speed & spells"
        caption="Speed history from your analysed sessions · Beta"
        onPress={() => router.push("/speed-gun")}
      />
      {!active.length && matches.length > 0 && (
        <ListRow
          icon="matches"
          title="All matches"
          caption={`${matches.length} saved on this phone`}
          onPress={() => router.navigate("/matches")}
        />
      )}
    </Screen>
  );
}

function Tile({
  icon,
  title,
  caption,
  primary,
  onPress,
}: {
  icon: IconName;
  title: string;
  caption: string;
  primary: boolean;
  onPress: () => void;
}) {
  const t = useTheme(),
    c = t.color,
    fg = primary ? c.onAccent : c.textPrimary;
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={title}
      accessibilityHint={caption}
      onPress={onPress}
      style={({ pressed }) => ({
        flex: 1,
        minHeight: 120,
        padding: t.space.m,
        gap: t.space.xs,
        justifyContent: "space-between",
        borderRadius: t.radius.card,
        borderCurve: "continuous",
        backgroundColor: primary ? c.accent : c.surface,
        borderWidth: 1,
        borderColor: primary ? c.accent : c.stroke,
        opacity: pressed ? 0.8 : 1,
        transform: [{ scale: pressed ? 0.98 : 1 }],
      })}
    >
      <View
        style={{
          width: 44,
          height: 44,
          borderRadius: 14,
          alignItems: "center",
          justifyContent: "center",
          backgroundColor: primary ? withAlpha(c.onAccent, 0.12) : c.surfaceHigh,
        }}
      >
        <Icon name={icon} color={fg} size={24} />
      </View>
      <View style={{ gap: 2 }}>
        <Text {...wholeWords} style={[t.type.headline, { color: fg }]}>{title}</Text>
        <Text {...wholeWords} style={[t.type.caption, { color: primary ? fg : c.textSecondary }]}>
          {caption}
        </Text>
      </View>
    </Pressable>
  );
}

function LiveMatchCard({ stored, primary }: { stored: StoredMatch; primary: boolean }) {
  const t = useTheme(),
    c = t.color;
  const m = stored.match,
    state = replay(m),
    inn = state.innings.at(-1),
    batting = inn ? m.teams.find((x) => x.id === inn.battingTeam) : undefined,
    over = inn?.overs.filter((o) => o.balls.length).at(-1),
    title = m.teams.map((x) => x.name).join(" v "),
    shortTitle = m.teams.map((x) => x.shortName).join(" v ");
  const open = () =>
    router.navigate({ pathname: "/matches", params: { matchId: m.config.id } });
  const spoken = inn
    ? `${batting?.name ?? ""} ${spokenScore(inn.runs, inn.wickets)}, ${spokenOvers(inn.oversText)}`
    : "Awaiting toss";
  return (
    <Card>
      <Row style={{ justifyContent: "space-between" }}>
        <Tag kind="live" text="Live match" />
        <Text {...wholeWords} style={[t.type.caption, { color: c.textSecondary }]}>
          {shortDate(m.config.date)}
        </Text>
      </Row>
      <Text {...wholeWords} accessibilityRole="header" style={[t.type.headline, { color: c.textPrimary }]}>
        {title}
      </Text>
      <View accessible accessibilityLabel={spoken} style={{ gap: t.space.xs }}>
        {inn ? (
          <View style={{ flexDirection: "row", alignItems: "baseline", gap: t.space.xs, flexWrap: "wrap" }}>
            <Text {...wholeWords} style={[t.type.caption, { color: c.textSecondary, fontWeight: "600" }]}>
              {batting?.shortName}
            </Text>
            <Text {...wholeWords} maxFontSizeMultiplier={1.3} style={[t.type.display, { color: c.textPrimary }]}>
              {inn.runs}/{inn.wickets}
            </Text>
            <Text {...wholeWords} style={[t.type.number, { color: c.textSecondary }]}>({inn.oversText})</Text>
          </View>
        ) : (
          <Body>Awaiting toss</Body>
        )}
      </View>
      {!!over && (
        <View style={{ gap: 6 }}>
          <MicroLabel>{over.isComplete ? `Over ${over.number}` : "This over"}</MicroLabel>
          <Row gap={6}>
            {over.balls.map((b, i) => (
              <BallGlyph key={i} ball={b} size={24} />
            ))}
          </Row>
        </View>
      )}
      <Button
        variant={primary ? "primary" : "secondary"}
        icon="play"
        title="Resume scoring"
        accessibilityLabel={`Resume scoring, ${shortTitle}`}
        onPress={open}
      />
    </Card>
  );
}

function SessionRow({ session: s }: { session: Session }) {
  const t = useTheme();
  const r = s.result,
    balls = r.deliveries.length,
    status = statusWords[r.status],
    failed = r.status === "FAILED",
    weak = ["LOW_CONFIDENCE", "INSUFFICIENT_DATA", "PARTIALLY_ANALYZED"].includes(r.status);
  const caption = [
    shortDate(r.createdAt),
    `${balls} ${balls === 1 ? "ball" : "balls"}`,
    status,
    r.engine.isSimulated ? "Example data" : undefined,
  ]
    .filter(Boolean)
    .join(" · ");
  return (
    <ListRow
      icon={failed ? "close" : "ball"}
      iconColor={failed ? t.color.wicket : weak ? t.color.warning : t.color.textPrimary}
      title={sessionTitle(s.title, s.result.context.mode, s.result.createdAt)}
      caption={caption}
      trailing={r.engine.isSimulated ? <Tag kind="simulated" /> : undefined}
      onPress={() =>
        router.navigate({ pathname: "/analysis", params: { sessionId: s.id } })
      }
    />
  );
}

/** Nets ↔ middle: the latest net-session focus beside how the same batter gets out. */
function NetsMiddleCard({ link }: { link: NetsMiddle }) {
  const t = useTheme(),
    c = t.color;
  const half = (children: React.ReactNode) => (
    <View style={{ flex: 1, minWidth: 140, gap: 6 }}>{children}</View>
  );
  return (
    <Card micro="Nets ↔ middle" title={link.batterName}>
      <View style={{ flexDirection: "row", flexWrap: "wrap", gap: t.space.m, alignItems: "flex-start" }}>
        {half(
          <>
            <MicroLabel>From the nets</MicroLabel>
            {link.nets ? (
              <>
                <Text {...wholeWords} style={[t.type.headline, { color: c.textPrimary }]}>{link.nets.title}</Text>
                <ConfidenceBadge
                  level={link.nets.confidence.toLowerCase() as ConfidenceLevel}
                  sampleSize={link.nets.sampleSize}
                />
              </>
            ) : (
              <Body size="callout">No focus area in the latest net session yet.</Body>
            )}
          </>,
        )}
        <View
          accessibilityElementsHidden
          importantForAccessibility="no-hide-descendants"
          style={{ width: 4, alignSelf: "stretch", borderRadius: 2, backgroundColor: c.pitch }}
        />
        {half(
          <>
            <MicroLabel>In matches</MicroLabel>
            {link.middle ? (
              <Text {...wholeWords} style={[t.type.headline, { color: c.textPrimary }]}>
                {link.middle.of < 3
                  ? // Too few dismissals to call it a pattern (Maya, nice-to-have).
                    `Last out: ${link.middle.last} (${link.middle.of} ${link.middle.of === 1 ? "dismissal" : "dismissals"} so far)`
                  : `Out ${link.middle.howOut} in ${link.middle.count} of the last ${plural(link.middle.of, "dismissal")}`}
              </Text>
            ) : (
              <Body size="callout">Score your next match to link it to this session.</Body>
            )}
          </>,
        )}
      </View>
      {!!link.nets && link.nets.evidence > 0 && (
        <Button
          icon="play"
          title={`Review the ${link.nets.evidence} ${link.nets.evidence === 1 ? "ball" : "balls"}`}
          onPress={() =>
            router.navigate({ pathname: "/analysis", params: { sessionId: link.nets!.sessionId } })
          }
        />
      )}
    </Card>
  );
}
