# Crick Routes — Design language v0.1

Tokens: [`design/tokens.json`](../design/tokens.json) (source of truth for both platforms).

## Concept: *floodlit*

A night session under lights. Deep turf-black surfaces, chalk-white type, and a single
**volt** accent that means "this is the ball you're looking at". The pitch is the one warm
surface on screen, so the eye goes to the data.

| Principle | In practice |
|---|---|
| **The ball is the hero** | Volt marks only the selected/current delivery or the primary action. Nothing else is volt. |
| **Honesty is visible** | Low-confidence data is hollow and faded; every stat shows its *n*; simulated data carries a blue "Simulated" tag. |
| **Colour is never alone** | Contact result = colour **and** shape. Works in greyscale and for colour-blind users. |
| **Glass floats, content sits** | Glass (Liquid Glass on iOS 26+, material blur on 18–25) only on floating layers: player controls, filter bar, sheets, tab bar. Cards are solid. |
| **Big numbers, few of them** | One large rounded numeral per block, supported by a caption. No wall of stats. |
| **Motion explains** | Markers drop onto the pitch when analysis appears; selection springs; nothing loops. Reduce Motion → fades. |

## Pitch map

- Top-down from **behind the bowler** (TV view), batter's stumps at the top, 0–13 m shown.
- Length compressed vertically (a true-scale strip would be too tall to read on a phone); zone
  bands and labels make lengths legible.
- Off/leg sides labelled and **mirrored for left-handers** (logic stays in batter frame).
- Marker: shape + colour = contact result · fill = confidence · volt ring = selected · others dim
  to 35% when a filter or evidence reel is active.

## Analysis screen structure

```
Header (session, n balls, Simulated tag)
Video (sticky) — timecode, current ball, play/pause
Ball strip — one tick per delivery, tap to jump
[ Pitch map | Deliveries ]  + filter chips
Selected-ball card — each field with its confidence
Insights — focus areas & strengths → "Watch the N balls" (Evidence Reel)
```

One `AnalysisState` (current ball, filter, evidence set) drives video, strip, map and card, so
they can't drift apart.

## Platform notes

- **iOS:** SwiftUI, SF Pro Rounded numerals, native `TabView`, `.glassEffect` gated to iOS 26.
- **Android:** Compose + Material 3 components themed with these tokens; M3 bottom sheets and
  navigation bar instead of iOS glass; dynamic colour **off** (brand colours carry meaning).
