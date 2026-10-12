# Scoring contract notes (Android port)

> **Current context — 2026-10-12:** These are preserved Kotlin/Swift compatibility notes. The active shared scoring implementation is `packages/core/src/scoring/`; it consumes the same 16 golden fixtures. See [branch integration](../../docs/migration/branch-integration.md) for delivered raw-DEFLATE/Swift share-code interoperability evidence.

The Kotlin engine in `:core-scoring` follows the Swift reference
(`ios/Packages/CRCore/Sources/CRScoring`) exactly, quirks included. This page lists the quirks
we copied on purpose, the places where the contract text (`contract/scoring/README.md`) is
ambiguous or disagrees with the Swift code, and the small places where the two can't be
identical. **The contract was not changed**; anything here that needs a decision is under
"Questions for the owners".

## Swift behaviour we match on purpose

1. **Dates lose their fraction when written.** `config.date` and `correction.at` are parsed with
   or without fractional seconds (`10:00:00.250Z`), and the fraction is kept in memory, but
   encoding always writes whole seconds in UTC (`10:00:00Z`), as Swift's
   `Date.ISO8601FormatStyle()` does. So a file with a fractional date does not re-encode
   byte for byte. We truncate; we believe Swift truncates too (unverified, see Q3).
2. **`Correction.create` keeps `at` to the whole second** (Swift's `Correction.init` rounds down),
   while decoding keeps whatever the JSON says.
3. **Two enums are lenient, everything else is strict.** An unknown event `type`, correction
   `edit`, extra, dismissal kind, role, bowling style, shot distance, format or wall is a decoding
   error. But an unknown `battingHand` decodes as `UNKNOWN` (the analysis contract's
   `ContractEnum` rule) and an unknown stroke `type` as `other` (README v0.2). Neither
   re-encodes to the original string.
4. **`angleDeg`** is read as a number, rounded **half away from zero** (Swift's `rounded()`,
   not Kotlin's half-even `round`), then wrapped into −179…180. `-182.5` becomes `177`.
5. **Players omit absent optional fields** (`role`, `battingHand`, `bowlingStyle`), because Swift
   synthesises `ScoringPlayer`'s `Codable` (`encodeIfPresent`). Every other type writes `null`
   (see Q1).
6. **Integers.** A JSON number with an integral value is accepted for an `Int` field (`4` and
   `4.0`); a string (`"4"`) or a fraction (`4.5`) is an error.
7. **The result text in the golden projection uses the teams as set up** (`match.teams`), not
   the teams after player swaps, as the Swift test does. Team names can't be swapped, so this
   never shows.
8. **Swap validation** looks up which squad a player is in. Swift iterates a `Dictionary`
   (unordered); Kotlin uses squad order. They only differ if one ID is in both squads, which the
   setup screens prevent.
9. **Classifying a rejected correction** needs the reducer as it was before the failing step.
   Swift copies the reducer before every step; Kotlin replays the steps up to that point again.
   The reducer is deterministic, so the result is the same.
10. **Error messages.** `ScoringError.InvalidBall.reason` and `CorrectionRejection.message`
    are Swift's text word for word (the golden fixtures check codes; `ErrorTest` checks the
    messages). The Kotlin exception `message` of the other errors is for logs only; the UI should
    use `code` and `CorrectionRejection.message`.

## Where Kotlin and Swift can't be byte-identical

- **Escaping.** Swift's `JSONEncoder` writes `/` as `\/`; kotlinx.serialization doesn't. Both
  read either. Match files compare equal as JSON (the contract's rule: "re-encode to exactly the
  same JSON", which the Swift suite checks structurally too), and journals are per device, so
  this only matters if someone diffs raw bytes across platforms.
- **The replay fuzz** uses the same generator (SplitMix64) and the same mix of actions, but not
  Swift's `Int.random(in:using:)` algorithm, so the same seed gives different matches on the two
  platforms. Each platform's run is reproducible on its own.

## Questions for the owners (Dev decides; contract changes need a golden match)

1. **README example vs code.** The README's JSON example shows a player with
   `"bowlingStyle": null`, but the Swift encoder omits a player's absent fields (and the
   fixtures do too). Kotlin follows the code. Suggest fixing the example (docs-only).
2. **"zlib" in share codes.** The README says `d=<base64url(zlib(JSON))>`. Swift uses
   `NSData.compressed(using: .zlib)`, which (per Apple's documentation) produces **raw DEFLATE
   (RFC 1951) without the zlib header and checksum**. An Android port must use
   `Inflater(nowrap = true)`, not a zlib stream. Suggest the README say "raw DEFLATE" and add one
   golden share code (encoded on iOS) to `contract/scoring/` so both sides test against it.
   Not ported yet (Phase 2).
3. **Date formatting.** Confirm with a Swift test that `ISO8601FormatStyle` truncates (not
   rounds) `10:00:00.750Z` to `10:00:00Z`, and which offsets it accepts on parse (Kotlin accepts
   `Z`, `±hh:mm` and `±hhmm`). Suggest the README say "writers emit whole seconds, UTC, `Z`".
4. **`contract/tools/validate.py`** still doesn't validate `contract/scoring/`. Both engines'
   test suites do, so this is low priority.

## Ported (Phase 1)

Contract types v0.1–v0.4 (match, config, teams, players, events, corrections, house rules,
shots); the reducer and state, every validation and rejection code; `ReplayPlan` and correction
validation and classification; deliveries (ball-by-ball list), change log, `oversPhrase`,
`overs(bowledBy:)`; shot placement, regions, `placedShots`, `ShotZones`; house-rules header text,
presets, `wallBall`, `StatsFormatFilter`; `CareerStats` (batting, bowling, leaderboards) and
`StatsCache`; the `MatchJournal` line format and recovery.

## Left for Phase 2

- **Share codes** (`SharePayload.swift`: QR/link encoding, token log, `TeamImportPlan`): needs
  the raw-DEFLATE answer above and a pure-Kotlin or platform inflater.
- **Durable file writes** (Swift `DurableFile`: append + `fsync`, atomic rename): app layer.
- The Swift unit suites not ported one to one (`LawTests`, `UndoTests`, `HouseRulesTests`, most
  of `CorrectionTests`, `ShotTests`, `PerformanceTests`). The behaviour they check is covered by
  the 16 golden matches and the two replay fuzzers, but porting them gives faster, clearer
  failures.
