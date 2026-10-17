import { useEffect, useState } from "react";
import { Animated, Pressable, ScrollView, Text, View } from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import {
  shotRegion,
  shotRegions,
  strokeTypes,
  type ShotDistance,
  type ShotPlacement,
  type StrokeType,
} from "@crick-routes/core/src/scoring/shots";
import { FieldMap, FieldSides } from "../../components/FieldMap";
import { distanceWords } from "../../components/fieldGeometry";
import { strokeWords } from "../../components/wagonWheelText";
import { Chip, MicroLabel, useScreenReader } from "../../components/ui";
import { useFocusOnMount } from "../../components/a11y";
import { motion, useReducedMotion, useTheme } from "../../design";
import type { ShotPrompt } from "../../data/preferencesRepository";
import type { ShotRequest } from "./shots";

/**
 * The placement for a tap or a region: a boundary always reaches the rope; a ball that didn't
 * reach it can't be stored as "boundary" (it's the outfield at most). The stroke is the one the
 * scorer picked, or the region's usual stroke.
 */
export function placementFor(
  request: Pick<ShotRequest, "boundary">,
  at: { angleDeg: number; distance: ShotDistance },
  stroke: StrokeType | "auto",
): ShotPlacement {
  return {
    angleDeg: at.angleDeg,
    distance: request.boundary ? "boundary" : at.distance === "boundary" ? "outer" : at.distance,
    type: stroke === "auto" ? shotRegion(at.angleDeg).defaultShot : stroke,
  };
}

/**
 * "Where did it go?" A compact panel above the keypad after a scoring ball. The ball is already
 * saved: one tap on the field records the placement and closes the panel; Skip is one tap; the
 * next key on the pad skips it too. It never blocks the next ball.
 */
export function ShotSheet({
  request,
  batterName,
  hand,
  mode,
  onPlace,
  onSkip,
  fullScreen = false,
}: {
  request: ShotRequest;
  batterName: string;
  hand?: string | null;
  mode: ShotPrompt;
  onPlace: (shot: ShotPlacement) => void;
  onSkip: () => void;
  /** Large text (panel #3): the whole screen, regions as a list by default, one per row. */
  fullScreen?: boolean;
}) {
  const t = useTheme(),
    c = t.color,
    reduced = useReducedMotion(),
    screenReader = useScreenReader();
  const [stroke, setStroke] = useState<StrokeType | "auto">("auto"),
    [listMode, setListMode] = useState(fullScreen),
    [distance, setDistance] = useState<ShotDistance>(request.boundary ? "boundary" : "outer");
  const [enter] = useState(() => new Animated.Value(0));
  const focus = useFocusOnMount<View>();
  useEffect(() => {
    Animated.timing(enter, {
      toValue: 1,
      duration: reduced ? motion.reduced : motion.select,
      useNativeDriver: true,
    }).start();
  }, [enter, reduced]);
  const list = listMode || screenReader;
  const runs = request.boundary ? (request.runs === 6 ? "SIX" : "FOUR") : `${request.runs} ${request.runs === 1 ? "run" : "runs"}`;
  const place = (at: { angleDeg: number; distance: ShotDistance }) => onPlace(placementFor(request, at, stroke));
  if (fullScreen)
    return (
      <SafeAreaView testID="shotSheet" edges={["top", "left", "right", "bottom"]} style={{ flex: 1, backgroundColor: c.backgroundRaised }}>
        <ScrollView testID="shotSheet.fullScreen" contentContainerStyle={{ padding: t.space.m, gap: t.space.s }} keyboardShouldPersistTaps="handled">
          {body()}
        </ScrollView>
      </SafeAreaView>
    );
  return (
    <Animated.View
      testID="shotSheet"
      style={{
        opacity: enter,
        transform: [{ translateY: enter.interpolate({ inputRange: [0, 1], outputRange: [reduced ? 0 : 40, 0] }) }],
        backgroundColor: c.backgroundRaised,
        borderTopLeftRadius: t.radius.card,
        borderTopRightRadius: t.radius.card,
        borderWidth: t.name === "sunlight" ? 2 : 1,
        borderBottomWidth: 0,
        borderColor: t.name === "sunlight" ? c.stroke : c.strokeStrong,
        paddingHorizontal: t.space.m,
        paddingTop: t.space.s,
        paddingBottom: t.space.xs,
        gap: t.space.xs,
      }}
    >
      {body()}
    </Animated.View>
  );
  function body() {
    return (
    <>
      <View style={{ flexDirection: "row", alignItems: "center", gap: t.space.xs }}>
        <View
          ref={focus}
          accessible
          accessibilityRole="header"
          accessibilityLabel={`Where did it go? ${batterName}, ${runs.toLowerCase()}`}
          style={{ flex: 1, gap: 2 }}
        >
          <Text style={[t.type.headline, { color: c.textPrimary }]}>Where did it go?</Text>
          <View style={{ flexDirection: "row", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
            <Text numberOfLines={1} style={[t.type.caption, { color: c.textSecondary, flexShrink: 1 }]}>
              {batterName}
            </Text>
            <Text
              style={[
                t.type.micro,
                {
                  color: request.boundary ? c.boundary : c.textPrimary,
                  borderWidth: 1.5,
                  borderColor: request.boundary ? c.boundary : c.strokeStrong,
                  borderRadius: t.radius.chip,
                  paddingHorizontal: 6,
                  overflow: "hidden",
                },
              ]}
            >
              {runs}
            </Text>
          </View>
        </View>
        {!screenReader && (
          <Pressable
            accessibilityRole="button"
            accessibilityLabel={listMode ? "Show the field map" : "Pick a region from a list"}
            onPress={() => setListMode(!listMode)}
            style={{ minHeight: 44, minWidth: 44, paddingHorizontal: t.space.xs, justifyContent: "center" }}
          >
            <Text style={[t.type.callout, { color: c.textSecondary, fontWeight: "600" }]}>{listMode ? "Map" : "List"}</Text>
          </Pressable>
        )}
        <Pressable
          testID="shotSheet.skip"
          accessibilityRole="button"
          accessibilityLabel="Skip"
          accessibilityHint="Keeps the ball without a placement"
          onPress={onSkip}
          style={({ pressed }) => ({
            minHeight: 44,
            paddingHorizontal: t.space.m,
            borderRadius: t.radius.control,
            borderWidth: 1,
            borderColor: c.strokeStrong,
            justifyContent: "center",
            opacity: pressed ? 0.7 : 1,
          })}
        >
          <Text style={[t.type.callout, { color: c.textPrimary, fontWeight: "700" }]}>Skip</Text>
        </Pressable>
      </View>
      <ScrollView
        horizontal
        showsHorizontalScrollIndicator={false}
        accessibilityLabel="Stroke"
        contentContainerStyle={{ gap: t.space.xs, alignItems: "center" }}
      >
        <Chip title="Auto" accessibilityLabel="Stroke: picked from where it went" selected={stroke === "auto"} onPress={() => setStroke("auto")} />
        {strokeTypes.map((s) => (
          <Chip key={s} title={strokeWords[s]} accessibilityLabel={`Stroke: ${strokeWords[s]}`} selected={stroke === s} onPress={() => setStroke(s)} />
        ))}
      </ScrollView>
      {list ? (
        <View style={{ gap: t.space.xs }}>
          {!request.boundary && (
            <View accessibilityRole="radiogroup" accessibilityLabel="Distance" style={{ flexDirection: "row", gap: t.space.xs }}>
              {(["inner", "outer"] as const).map((d) => (
                <Chip key={d} title={distanceWords[d]} selected={distance === d} onPress={() => setDistance(d)} />
              ))}
            </View>
          )}
          <View style={{ flexDirection: "row", flexWrap: "wrap", gap: t.space.xs }}>
            {shotRegions.map((r) => (
              <Pressable
                key={r.id}
                accessibilityRole="button"
                accessibilityLabel={`${r.title}, ${r.id === "straight" ? "straight" : r.offSide ? "off side" : "leg side"}, ${distanceWords[distance].toLowerCase()}`}
                accessibilityHint="Records where the ball went"
                onPress={() => place({ angleDeg: r.centreAngle, distance })}
                style={({ pressed }) => ({
                  flexBasis: fullScreen ? "100%" : "47%",
                  flexGrow: 1,
                  minHeight: 48,
                  justifyContent: "center",
                  paddingHorizontal: t.space.s,
                  borderRadius: t.radius.control,
                  backgroundColor: pressed ? c.surfaceHigh : c.surface,
                  borderWidth: 1,
                  borderColor: c.strokeStrong,
                })}
              >
                <Text style={[t.type.callout, { color: c.textPrimary, fontWeight: "600" }]}>{r.title}</Text>
                <MicroLabel>{r.id === "straight" ? "Straight" : r.offSide ? "Off side" : "Leg side"}</MicroLabel>
              </Pressable>
            ))}
          </View>
        </View>
      ) : (
        <View style={{ gap: 2 }}>
          <FieldMap hand={hand} maxWidth={fullScreen ? 380 : 220} onPlace={place} testID="shotSheet.field" />
          <FieldSides hand={hand} />
        </View>
      )}
      <Text style={[t.type.caption, { color: c.textTertiary }]}>
        {`Asked after ${mode === "every" ? "every scoring shot" : "boundaries"}. Change it in More actions.`}
      </Text>
    </>
    );
  }
}
