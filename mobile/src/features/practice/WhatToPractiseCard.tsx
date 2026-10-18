import { useState } from "react";
import { View } from "react-native";
import { router } from "expo-router";
import { drills } from "@crick-routes/core/src/analysis";
import { Body, Button, Card, Chip, EmptyState, MicroLabel, Row } from "../../components/ui";
import { Sheet } from "../../components/Sheet";
import { ConfidenceBadge } from "../../components/ConfidenceBadge";
import type { ConfidenceLevel } from "../../components/confidence";
import { humanDate, plural, useTheme } from "../../design";
import type { FocusItem, Practise } from "./whatToPractise";

/**
 * "What to practise" (cycle 4c, panel #1: nobody found it). The same card on Home and on each
 * player profile: up to three focus areas, each with its evidence (counts, sample size, the
 * confidence badge for measured nets data), a link to the balls or dismissals behind it and a
 * drill. With too little data it says so and offers one thing to do.
 */
export function WhatToPractiseCard({
  practise,
  playerId,
  owner,
  emptyAction,
  chooser,
  linker,
}: {
  practise: Practise;
  /** Links matches evidence to this player's dismissals. */
  playerId?: string;
  /** "you" on Home for the phone's own player, or a name on a profile. */
  owner: "you" | string;
  /** The one action when there's nothing yet (primary unless the screen already has one). */
  emptyAction: { title: string; onPress: () => void; primary?: boolean };
  /** Several batters have data: pick whose card this is (one tap). */
  chooser?: { players: { id: string; name: string }[]; selected?: string; onSelect: (id: string) => void };
  /** Sessions aren't linked to anyone yet: link the latest to a player in one tap. */
  linker?: { players: { id: string; name: string }[]; onLink: (id: string) => void; busy?: boolean };
}) {
  const t = useTheme();
  const [drill, setDrill] = useState<string | null>(null);
  const chosen = drills.find((d) => d.id === drill);
  const you = owner === "you";
  const sources = [
    practise.sessionsUsed ? plural(practise.sessionsUsed, "net session") : "",
    practise.dismissalsUsed ? plural(practise.dismissalsUsed, "recent out") : "",
  ].filter(Boolean);
  return (
    <Card micro="What to practise" title={you ? "Your next session" : `${owner}'s next session`}>
      {!!chooser && chooser.players.length > 1 && (
        <Row>
          {chooser.players.map((p) => (
            <Chip key={p.id} title={p.name} selected={p.id === chooser.selected} onPress={() => chooser.onSelect(p.id)} />
          ))}
        </Row>
      )}
      {practise.state === "empty" ? (
        <EmptyState
          art="stumps"
          title="Nothing to suggest yet"
          message={
            practise.dismissalsUsed > 0 && practise.dismissalsUsed < 3
              ? `Record a net session, or score a few more innings (${plural(practise.dismissalsUsed, "out")} so far), and we'll suggest what to work on.`
              : "Record a net session or score a few innings, and we'll suggest what to work on."
          }
        >
          <Button
            variant={emptyAction.primary === false ? "secondary" : "primary"}
            icon="analysis"
            title={emptyAction.title}
            onPress={emptyAction.onPress}
          />
        </EmptyState>
      ) : (
        <>
          {!!sources.length && <Body size="caption">{`From ${you ? "your" : `${owner}'s`} last ${sources.join(" and ")}.`}</Body>}
          {practise.items.map((item, i) => (
            <FocusRow key={item.id} item={item} index={i} playerId={playerId} onDrill={setDrill} />
          ))}
        </>
      )}
      {!!linker && linker.players.length > 0 && (
        <View style={{ gap: t.space.xs }}>
          <Body size="callout">Whose batting is your latest session? Link it and it counts for that player too.</Body>
          <Row>
            {linker.players.map((p) => (
              <Chip key={p.id} title={p.name} selected={false} disabled={linker.busy} onPress={() => linker.onLink(p.id)} />
            ))}
          </Row>
        </View>
      )}
      <Sheet visible={!!chosen} title={chosen?.title ?? "Drill"} onClose={() => setDrill(null)}>
        {chosen && (
          <>
            <Body>{chosen.why}</Body>
            <MicroLabel>Set up</MicroLabel>
            <Body>{chosen.setup}</Body>
            <MicroLabel>Steps</MicroLabel>
            {chosen.steps.map((step, i) => (
              <Body key={i} tone="primary">{`${i + 1}. ${step}`}</Body>
            ))}
            <MicroLabel>Target</MicroLabel>
            <Body>{chosen.target}</Body>
          </>
        )}
      </Sheet>
    </Card>
  );
}

function FocusRow({
  item,
  index,
  playerId,
  onDrill,
}: {
  item: FocusItem;
  index: number;
  playerId?: string;
  onDrill: (id: string) => void;
}) {
  const t = useTheme();
  return (
    <View
      style={{
        gap: t.space.xs,
        paddingTop: index ? t.space.s : 0,
        borderTopWidth: index ? 1 : 0,
        borderTopColor: t.color.stroke,
      }}
    >
      <MicroLabel>{item.kind === "nets" ? `From the nets · ${humanDate(item.sessionDate)}` : "From scored matches"}</MicroLabel>
      <Body tone="primary" size="headline">
        {item.title}
      </Body>
      <Body size="callout">{item.evidence}</Body>
      {item.kind === "nets" ? (
        <>
          <ConfidenceBadge level={item.confidence.toLowerCase() as ConfidenceLevel} sampleSize={item.sampleSize} />
          {item.evidenceIds.length > 0 && (
            <Button
              icon="play"
              title={`Watch the ${plural(item.evidenceIds.length, "ball")}`}
              onPress={() =>
                router.navigate({
                  pathname: "/analysis",
                  params: { sessionId: item.sessionId, deliveryId: item.evidenceIds[0]! },
                })
              }
            />
          )}
          {!!item.drill && (
            <Button variant="quiet" title={`Drill: ${item.drill.title}`} onPress={() => onDrill(item.drill!.id)} />
          )}
        </>
      ) : (
        <>
          <Body size="caption">Scored records, so no confidence badge: each out is a fact.</Body>
          {!!playerId && (
            <Button
              icon="stumps"
              title={item.linkedClips ? `See the outs and ${plural(item.linkedClips, "linked clip")}` : "See the outs"}
              onPress={() => router.push({ pathname: "/dismissals", params: { playerId } })}
            />
          )}
        </>
      )}
    </View>
  );
}
