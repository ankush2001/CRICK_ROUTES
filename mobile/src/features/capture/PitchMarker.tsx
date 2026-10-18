import { useMemo, useState } from "react";
import { Modal, Pressable, ScrollView, Text, View } from "react-native";
import { SafeAreaView } from "react-native-safe-area-context";
import Svg, { Circle, Line, Polyline } from "react-native-svg";
import { VideoView, type VideoPlayer } from "expo-video";
import { Body, Button, Row, wholeWords } from "../../components/ui";
import { useTheme } from "../../design";
import { pitchPointSteps } from "./captureTiming";
import { fitPitch, type Hand, type PitchFit } from "./analysisSetupModel";

type Point = [number, number];

/**
 * "Mark the pitch" (analysis rescue B): a full-screen, pinch-to-zoom frame where the user taps
 * the two stump bases and the ends of both creases, then checks the pitch we fitted drawn back
 * on the picture: "Does this pitch line up?" Only sighted users get here; VoiceOver users skip
 * it and still get batting movement.
 */
export function PitchMarker({
  player,
  videoWidth,
  videoHeight,
  hand,
  initial,
  onDone,
  onCancel,
  onSkip,
}: {
  player: VideoPlayer;
  videoWidth: number;
  videoHeight: number;
  hand: Hand;
  initial: Point[];
  onDone: (points: Point[], fit: Extract<PitchFit, { ok: true }>) => void;
  onCancel: () => void;
  /** "I can't see this line": analyse without length and speed. */
  onSkip: () => void;
}) {
  const t = useTheme(),
    c = t.color;
  const [points, setPoints] = useState<Point[]>(initial),
    [box, setBox] = useState({ width: 0, height: 0 }),
    [adjusting, setAdjusting] = useState<number | "pick" | null>(null),
    [cantSee, setCantSee] = useState(false);
  const fit = useMemo(
    () => (points.length === 6 ? fitPitch(points, hand, videoWidth, videoHeight) : null),
    [points, hand, videoWidth, videoHeight],
  );
  // The frame at its real shape, as large as the screen allows.
  const scale = Math.min(box.width / videoWidth, box.height / videoHeight) || 0,
    fw = videoWidth * scale,
    fh = videoHeight * scale;
  const step = pitchPointSteps[points.length];
  const instruction =
    adjusting === "pick"
      ? "Tap the dot you want to move."
      : typeof adjusting === "number"
        ? `Tap where “${pitchPointSteps[adjusting]!.short}” should be.`
        : step
          ? step.label
          : fit?.ok
            ? "Does this pitch line up?"
            : "These points don't fit yet.";

  function tap(x: number, y: number) {
    if (!fw || !fh) return;
    const p: Point = [x / fw, y / fh];
    if (p.some((v) => v < 0 || v > 1)) return;
    if (adjusting === "pick") {
      // The nearest dot within a finger's width.
      let best = -1,
        dist = 30;
      points.forEach((q, i) => {
        const d = Math.hypot((q[0] - p[0]) * fw, (q[1] - p[1]) * fh);
        if (d < dist) {
          dist = d;
          best = i;
        }
      });
      if (best >= 0) setAdjusting(best);
      return;
    }
    if (typeof adjusting === "number") {
      setPoints(points.map((q, i) => (i === adjusting ? p : q)));
      setAdjusting(null);
      return;
    }
    if (points.length < 6) setPoints([...points, p]);
  }

  return (
    <Modal visible animationType="slide" presentationStyle="fullScreen" onRequestClose={onCancel}>
      <SafeAreaView style={{ flex: 1, backgroundColor: c.background }}>
        <View style={{ paddingHorizontal: t.space.m, paddingTop: t.space.s, gap: t.space.xs }}>
          <Row>
            <Text accessibilityRole="header" {...wholeWords} style={[t.type.title2, { color: c.textPrimary, flex: 1 }]}>
              Mark the pitch
            </Text>
            <Button variant="quiet" title="Cancel" onPress={onCancel} />
          </Row>
          <Text
            accessibilityLiveRegion="polite"
            {...wholeWords}
            style={[t.type.headline, { color: c.textPrimary }]}
          >
            {step && adjusting === null ? `${points.length + 1} of 6 · ${instruction}` : instruction}
          </Text>
          {points.length === 0 && adjusting === null && (
            <Body size="caption">
              Pick a frame where you can see both sets of stumps and nobody stands in front. Pinch to zoom in for a precise tap.
            </Body>
          )}
        </View>
        <View
          testID="pitch-frame"
          style={{ flex: 1, margin: t.space.s }}
          onLayout={(e) => setBox({ width: e.nativeEvent.layout.width, height: e.nativeEvent.layout.height })}
        >
          <ScrollView
            maximumZoomScale={6}
            minimumZoomScale={1}
            centerContent
            bouncesZoom
            showsHorizontalScrollIndicator={false}
            showsVerticalScrollIndicator={false}
            contentContainerStyle={{ flexGrow: 1, alignItems: "center", justifyContent: "center" }}
          >
            <View style={{ width: fw, height: fh }}>
              <VideoView player={player} style={{ width: fw, height: fh }} contentFit="contain" nativeControls={false} />
              <Svg width={fw} height={fh} style={{ position: "absolute", left: 0, top: 0 }} pointerEvents="none">
                {fit?.ok &&
                  fit.outline.map((line, i) => (
                    <Polyline
                      key={i}
                      points={line.map(([u, v]) => `${u * fw},${v * fh}`).join(" ")}
                      stroke={c.accent}
                      strokeWidth={1.5}
                      fill="none"
                    />
                  ))}
                {points.map(([u, v], i) => (
                  <Dot key={i} x={u * fw} y={v * fh} active={adjusting === i} color={c.accent} ring={c.onAccent} />
                ))}
              </Svg>
              <Pressable
                accessibilityRole="button"
                accessibilityLabel={instruction}
                style={{ position: "absolute", left: 0, top: 0, width: fw, height: fh }}
                onPress={(e) => tap(e.nativeEvent.locationX, e.nativeEvent.locationY)}
              />
            </View>
          </ScrollView>
        </View>
        <View style={{ paddingHorizontal: t.space.m, paddingBottom: t.space.m, gap: t.space.xs }}>
          {cantSee ? (
            <>
              <Body tone="primary">
                Without both stump bases and both crease lines we can’t measure length or speed from this video. We’ll still analyse batting movement.
              </Body>
              <Button variant="primary" title="Skip length and speed" onPress={onSkip} />
              <Button title="Keep marking" onPress={() => setCantSee(false)} />
            </>
          ) : fit && adjusting === null ? (
            fit.ok ? (
              <>
                <Body size="callout">The drawn lines should sit on the pitch, creases and stumps.</Body>
                <Button variant="primary" title="Yes, it lines up" onPress={() => onDone(points, fit)} />
                <Button title="Adjust a dot" onPress={() => setAdjusting("pick")} />
              </>
            ) : (
              <>
                <Body tone="warning">{fit.reason}</Body>
                <Button title="Adjust a dot" onPress={() => setAdjusting("pick")} />
                <Button title="Start again" onPress={() => setPoints([])} />
              </>
            )
          ) : (
            <>
              {points.length === 0 && (
                <Row stackWhenLarge>
                  <Button title="Back 1 second" onPress={() => { player.pause(); player.seekBy(-1); }} />
                  <Button title="Forward 1 second" onPress={() => { player.pause(); player.seekBy(1); }} />
                </Row>
              )}
              <Row stackWhenLarge>
                <Button
                  title="Undo"
                  icon="undo"
                  disabled={!points.length || adjusting !== null}
                  onPress={() => setPoints(points.slice(0, -1))}
                />
                <Button variant="quiet" title="I can't see this" onPress={() => setCantSee(true)} />
              </Row>
            </>
          )}
        </View>
      </SafeAreaView>
    </Modal>
  );
}

function Dot({ x, y, active, color, ring }: { x: number; y: number; active: boolean; color: string; ring: string }) {
  const r = active ? 9 : 6;
  return (
    <>
      <Circle cx={x} cy={y} r={r + 2} fill={ring} />
      <Circle cx={x} cy={y} r={r} fill={color} />
      <Line x1={x - r - 6} y1={y} x2={x + r + 6} y2={y} stroke={color} strokeWidth={1} />
      <Line x1={x} y1={y - r - 6} x2={x} y2={y + r + 6} stroke={color} strokeWidth={1} />
    </>
  );
}
