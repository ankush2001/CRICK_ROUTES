# Scoring contract v0.4

v0.4 adds box cricket and house rules (Cycle 2 #6): an optional `format` and `houseRules` in the
config and an optional `wall` on a ball (see "v0.4 additions" below). All optional and additive:
every v0.1–v0.3 file decodes and re-encodes unchanged, and a standard match replays exactly as
before.

v0.3 added one event type, `correction`: edit any past ball, the bowler of whole overs, or swap
a player, with nothing already recorded rewritten (see "v0.3 additions" below). It is additive:
every v0.1 and v0.2 file still decodes and re-encodes byte for byte, and a log without
corrections replays exactly as before. An older app refuses a log that contains a correction
(unknown `type`) rather than showing the uncorrected score.

v0.2 added optional, backward-compatible fields: a ball's `shot` placement and the match
roles `ownerAccountID` / `scorerAccountIDs` (see "v0.2 additions" below).

The format shared by the active TypeScript core (`packages/core/src/scoring/`) and the preserved Swift (`CRScoring`) and Kotlin engines, plus 16 golden fixtures used for conformance. Spec: [docs/SCORING.md](../../docs/SCORING.md).

## Files

| Path | Purpose |
|---|---|
| `match.schema.json` | A `Match`: config, squads, players and the ball-by-ball events (JSON Schema 2020-12) |
| `fixture.schema.json` | A golden fixture: `match` + optional `then` steps + `expected` state |
| `fixtures/*.json` | Hand-checked scenarios; each `description` spells out the arithmetic behind `expected` |

`contract/tools/validate.py` doesn't know about this folder yet; the Swift suite
(`CRScoringTests/GoldenFixtureTests`) loads every fixture.

## JSON format

Only events are stored. Scorecards, results and stats are always derived by replaying them.

```jsonc
{
  "config": { "id": "m1", "teamA": "strikers", "teamB": "titans", "oversPerInnings": 20,
              "ballsPerOver": 6, "playersPerSide": 11, "maxOversPerBowler": 4,
              "wideRuns": 1, "noBallRuns": 1, "date": "2026-09-29T10:00:00Z", "venue": null },
  "teams":   [ { "id": "strikers", "name": "Strikers", "shortName": "STR", "colorHex": "#F97316",
                 "playerIDs": ["asha", "ben"] } ],
  "players": [ { "id": "asha", "name": "Asha", "role": "batter", "battingHand": "LEFT", "bowlingStyle": null } ],
  "events":  [ ... ]
}
```

Events are flat objects with a `"type"` discriminator (never Swift's `{"ball":{"_0":…}}` shape):

| `type` | Fields |
|---|---|
| `toss` | `winner` (team), `decision` (`bat` \| `bowl`) |
| `startInnings` | `batting` (team), `striker`, `nonStriker`, `bowler` |
| `ball` | `batRuns`, `extra` (`wide` \| `noBall` \| `bye` \| `legBye` \| null), `extraRuns`, `isBoundary`, `wicket` (`{kind, batter, fielder}` \| null), optional `shot` (`{angleDeg, distance, type}`, v0.2) |
| `newBatter`, `newBowler`, `retiredHurt` | `player` |
| `swapStrike`, `endInnings` | — |
| `correction` (v0.3) | `edit` (`ball` \| `overBowler` \| `swapPlayers`) and its fields, `by`, `byName`, `at` (see below) |

```json
{"type":"ball","batRuns":1,"extra":null,"extraRuns":0,"isBoundary":false,"wicket":null}
{"type":"ball","batRuns":1,"extra":"noBall","extraRuns":0,"isBoundary":false,"wicket":{"kind":"runOut","batter":"chen","fielder":null}}
{"type":"newBowler","player":"p7"}
```

Conventions:

- **IDs are plain strings.** Player and team IDs are separate namespaces.
- **Dates** are ISO 8601 strings (fractional seconds allowed), independent of any encoder date strategy.
- **Encoders write every key**, using `null` for missing optionals. **Decoders accept omitted keys**:
  `ball` fields default to `batRuns 0, extra null, extraRuns 0, isBoundary false, wicket null`;
  config `ballsPerOver 6, wideRuns 1, noBallRuns 1`.
- An unknown `type`, extra or dismissal kind is a decoding error (the event log must never be
  silently reinterpreted).
- `battingHand` uses the analysis contract's raw values (`RIGHT`, `LEFT`, `UNKNOWN`).
- **v0.2 optional fields are omitted when absent** (`shot`, `ownerAccountID`,
  `scorerAccountIDs`) rather than written as `null`, so logs and configs without them encode
  exactly as in v0.1. Decoders accept them omitted or `null`.

## v0.2 additions

### Shot placement (`ball.shot`)

```json
{"type":"ball","batRuns":4,"extra":null,"extraRuns":0,"isBoundary":true,"wicket":null,
 "shot":{"angleDeg":58,"distance":"boundary","type":"drive"}}
```

- **`angleDeg`** — whole degrees in the **batter frame**: `0` straight back past the bowler,
  positive = off side, negative = leg side, `180` straight behind the keeper (range −179…180;
  decoders round and wrap other values). A left-hander's cover drive is `+58`, the same as a
  right-hander's; only drawings are mirrored (`ShotPlacement.viewAngle(batterAngle:hand:)`:
  view = batter angle for right-handers and unknown, −batter angle for left-handers, on a field
  drawn from behind the batter with straight up).
- **`distance`** — `inner` (inside the 30-yard circle), `outer`, `boundary` (reached the rope).
- **`type`** — `drive`, `cut`, `pull`, `hook`, `flick`, `glance`, `sweep`, `reverseSweep`,
  `loft`, `defence`, `edge`, `other`, or `null`. Unknown values decode as `other` (a shot is an
  annotation, never part of the score, so it must not stop a match loading). An unknown
  `distance` is still a decoding error.
- A shot **never changes the score**: the reducer ignores it. It can be set on any ball except
  a wide or a retirement (`Match.setShot(_:forEventAt:)`).
- **Named regions** (`ShotRegion`, half-open `[lower, upper)` batter-frame ranges): straight
  −15…15, mid-off 15…40, cover 40…75, point 75…110, third man 110…180, fine leg −180…−125,
  square leg −125…−75, mid-wicket −75…−40, mid-on −40…−15.
- `Match.placedShots()` replays the events to attach the striker and bowler to each shot;
  `ShotZones` sums runs per region (wagon wheels, career scoring zones).

### Roles (`config.ownerAccountID`, `config.scorerAccountIDs`)

Optional strings from the app's account system. `scorerAccountIDs` absent, `null` or empty
means anyone holding the match may score. `MatchConfig.canScore(accountID:)` also allows a
`nil` account (signed out / no accounts): V1 can't verify identities across phones, so the list
only decides between known accounts on one phone. A server can enforce it later.

### Share codes (QR payloads)

`CRScoring/SharePayload.swift`. One string, used for QR codes and pasted links:

```
crickroutes://import?v=1&k=<team|match|handover>&d=<base64url(zlib(JSON))>&c=<crc32>
```

- `c` is the CRC-32 (IEEE, 8 lowercase hex digits) of `"<v>|<k>|<d>"`. A mismatch, another
  `v`, an unknown `k` or damaged data is rejected with a specific `ShareCodeError`.
- `team`: `{"team": ScoringTeam, "players": [ScoringPlayer]}` — names, roles, hands, styles.
  **Never phone numbers**: `ScoringPlayer` has no phone field; the app stores numbers separately.
- `match` (read-only snapshot) and `handover` (with scoring rights, plus
  `handover: {fromAccountID, issuedAt}`): `{config, teams, players, ids, ev}` where `ev` is the
  event log as space-separated tokens (players as indexes into `ids`, teams as `a`/`b`):
  `Tat`/`Tal` toss (bat/bowl), `Sa0,1,7` start innings, `B<runs>[x<w|n|b|l><extraRuns>][!][W<kind><batter>[,<fielder>]][@<angle>,<i|o|b>[,<type>]]`
  a ball (kinds `b c l r s h o f`; types `dr ct pu hk fl gl sw rs lo de ed ot`), `N3` new batter,
  `O9` new bowler, `R3` retired hurt, `X` swap strike, `E` end innings. Decoding replays the
  events, so an illegal log is rejected.
- A full T20 with a placement on every scoring shot is about 1,900 characters, inside one QR
  code (2,953 bytes at error correction L). Longer codes throw `.tooLarge` unless encoded with
  `maxLength: nil` (to share as a link); pasted codes over 400,000 characters are refused.

## v0.3 additions

### Corrections (`"type":"correction"`)

A scorer fixes a mistake after play has moved on by appending a correction. It references what
it changes (an event index, overs, or players), so the log only ever grows and the change log
can always be rebuilt. `Undo` on a correction reverts it.

```json
{"type":"correction","edit":"ball","target":12,"ball":{"batRuns":4,"extra":null,"extraRuns":0,"isBoundary":true,"wicket":null},
 "striker":null,"bowler":null,"newBatter":null,"by":"acc-1","byName":"Sam","at":"2026-09-29T11:00:00Z"}
{"type":"correction","edit":"overBowler","innings":1,"overs":[6,8],"bowler":"ravi","by":null,"byName":null,"at":"2026-09-29T11:00:00Z"}
{"type":"correction","edit":"swapPlayers","player":"batter3","with":"ravi","by":null,"byName":null,"at":"2026-09-29T11:00:00Z"}
```

| `edit` | Fields | Meaning |
|---|---|---|
| `ball` | `target`, `ball`, `striker`?, `bowler`?, `newBatter`? | The recorded `ball` at index `target` was really `ball` (runs, extras, boundary, dismissal; a null `wicket` removes one). `striker`: who faced it (one of the two batters in). `bowler`: who bowled this ball only. `newBatter`: who came in after a wicket added to a ball recorded without one. |
| `overBowler` | `innings`, `overs`, `bowler` | `bowler` bowled every ball of these overs (1-based) of that innings (1-based), e.g. overs `[6, 8]` went to the wrong bowler. |
| `swapPlayers` | `player`, `with` | Exchange the two IDs everywhere: squads, balls, dismissals, bowling. If only one was in the match it's a replacement ("Batter 3 was really Ravi"). |

`by` (account ID) and `byName` (display name then) may be null; `at` is ISO 8601 to the second.
Encoders write every field of the edit (null for missing optionals).

**Replay** (`ReplayPlan` in `CRScoring/Correction.swift`, port it 1:1):

1. Walk the log in order. Play events become steps. A correction changes earlier steps only:
   - `ball` replaces its target's ball and its striker/bowler/new-batter choices (the latest
     correction of a ball wins). A retirement stays a retirement and a delivery a delivery.
     A new batter is kept only when the corrected ball adds a wicket to one recorded without.
   - `overBowler` sets the bowler of those overs for events recorded *before* the correction
     (a bowler picked after it still counts). A `newBowler` or `startInnings` that opens one of
     those overs, or changes bowler inside it, is superseded by it.
   - `swapPlayers` exchanges the two IDs in every step so far, in the squads and in earlier
     `overBowler` choices. Events recorded after it already use the new identities.
2. A ball recorded with a wicket that now has none drops the `newBatter` that answered it: the
   first one after it and before the correction that removed it, stopping at the next ball,
   retirement or innings.
3. Reduce each step. For a corrected ball: its `bowler` bowls that ball only (in the field, not
   in the previous over, one ball under the limit), then the recorded bowler resumes; its
   `striker` faces it (swap ends before, swap back after); if the correction changed whether an
   odd number of runs was run (`runsRun % 2`), swap ends after it, so the batters stay at the
   ends they were recorded at and **only the edited ball changes**; `newBatter` comes in after it.

**Validation** (`Match.record(.correction)`): the whole match is replayed with the correction.
It is rejected, and nothing changes, when it throws `invalidCorrection.<code>`:

| Code | When |
|---|---|
| `notABall` | `target` isn't a recorded ball before the correction |
| `retirement` | a retirement would become a delivery, or the reverse |
| `invalidBall` | the corrected ball breaks a law (caught off a wide, runs with bowled…) |
| `playerNotBatting` | `striker` wasn't at the crease for that ball |
| `newBatterNeeded` | a wicket was added, play went on, and no `newBatter` was given |
| `playerAlreadyOut`, `unknownPlayer` | a later event (or the edit) no longer fits |
| `consecutiveOvers`, `overLimit` | a bowler would bowl two overs in a row, or past `maxOversPerBowler` |
| `overLengthChanged` | a finished over would have a different number of deliveries (a wide or no-ball added or removed) |
| `inningsWouldEnd` | the innings would already be over (all out, overs used, target reached) before later play: e.g. a wicket after all out, or more balls than the overs allow |
| `inningsWouldNotEnd` | the innings would still be going, but the next one was already started |
| `overNotBowled` | an `overBowler` over that hasn't been bowled |
| `swapAcrossTeams` | the two players are on different sides |
| `noChange` | the correction changes nothing |
| `laterEventInvalid` | any other later event that no longer fits |

A correction may change the result (or reopen a finished chase): the change log shows it.

Share codes carry a correction as one token, `C<base64url(JSON)>`, with the JSON fields above.

## v0.4 additions

### Box cricket and house rules (`config.format`, `config.houseRules`, `ball.wall`)

Cycle 2 #6. All optional and additive: a config without `format` and `houseRules` is standard
cricket and replays exactly as before, and every v0.1–v0.3 file decodes and re-encodes
unchanged. Encoders omit `format`, `houseRules` and `ball.wall` when absent.

```json
"config": { "...": "...", "ballsPerOver": 6, "playersPerSide": 6, "maxOversPerBowler": 2, "wideRuns": 1, "noBallRuns": 1,
            "format": "box",
            "houseRules": { "lastManStanding": true,
                            "sideWall": {"runs": 1, "out": false}, "backWall": {"runs": 2, "out": false}, "roof": {"runs": 0, "out": true},
                            "rebowlNoBalls": true, "freeHit": true, "retireAt": null, "retiredCanReturn": false } }
{"type":"ball","batRuns":1,"extra":null,"extraRuns":0,"isBoundary":false,"wicket":null,"wall":"sideWall"}
{"type":"ball","batRuns":0,"extra":null,"extraRuns":0,"isBoundary":false,"wicket":{"kind":"caught","batter":"asha","fielder":null},"wall":"roof"}
```

- **`format`** — `standard`, `box`, `gully` or `custom`: the setup preset. A label and the
  source of defaults only (`MatchFormat.preset`); every rule stays editable. Unknown values are
  a decoding error.
- **Existing fields are the first house rules:** balls per over (`ballsPerOver`), the overs per
  bowler cap (`maxOversPerBowler`), players per side (any number from 2) and runs per wide or
  no-ball (`wideRuns`, `noBallRuns`).
- **`houseRules`** — every key written by encoders (null for a wall without a rule); decoders
  take omitted keys as the defaults: `lastManStanding false`, walls `null`,
  `rebowlNoBalls true`, `freeHit false`, `retireAt null`, `retiredCanReturn false`.

| Rule | Engine behaviour |
|---|---|
| `lastManStanding` | All out at `playersPerSide` wickets (not `− 1`). When one batter is left at the crease and nobody can join them (every other wicket has fallen, or nobody is left to bat), there is no new-batter prompt: they bat on alone (`nonStriker` null, `MatchState.lastManStanding`), on strike, and keep strike after odd runs and at the end of an over. `swapStrike` is refused. A chase is won by `playersPerSide − wickets` wickets. |
| `sideWall`, `backWall`, `roof` | A ball with `wall` set scores the wall's fixed `runs` off the bat (`batRuns`; not run, so strike doesn't change; not a boundary; extra null or no-ball; no extra runs). With `out`, it must be `caught` of the striker with 0 runs, credited to the bowler, no fielder needed; off a no-ball or on a free hit it is not out and worth 0. A `wall` the match has no rule for, or a value that doesn't match the rule, is `invalidBall`. |
| `rebowlNoBalls: false` | A no-ball counts as one of the over's balls (`legalBalls` of the innings, the over and the bowler). Penalty, batter's ball faced, free hit and "only run out" still apply. |
| `freeHit` | After a no-ball the next delivery is a free hit (`MatchState.isFreeHit`): only run out and obstructing the field can dismiss (`invalidBall` otherwise). A wide keeps it for the next ball; any other delivery uses it up. A retirement doesn't. |
| `retireAt` | After a delivery, a striker not out on `retireAt` runs or more retires not out (`BatterLine.retiredAtCap`; not a wicket, no fall of wicket) and their end is vacated, when someone who hasn't batted is still waiting, fewer than `playersPerSide − 1` wickets are down and the innings goes on (overs left, target not reached). A batter who came back never retires again. A wicket and a retirement off one ball leave both ends empty: `newBatter` is asked twice. |
| `retiredCanReturn` | Once nobody fresh is left, batters retired at the cap are offered (`yetToBat`, in batting order) and `newBatter` accepts them: their innings carries on. |

- **Stats separation.** `MatchConfig.usesHouseRules` is true for a `box` or `gully` format, or
  any active house rule. Balls per over, overs per bowler, players per side and wide/no-ball runs
  alone don't tag a match (they existed before v0.4). `StatsFormatFilter` (`standardOnly`, the
  default; `houseRules`; `all`) picks the matches `CareerStats` and `StatsCache` count.
- **Header line.** `MatchConfig.houseRulesSummary`: "House rules: Box cricket · 6 a side · 2 overs
  per bowler · last man standing · side wall +1 · back wall +2 · roof = out · free hit".
- **Share codes** carry the config in its JSON and a wall hit as a ball token suffix
  `#<s|k|r>` (side wall, back wall, roof). An older app refuses the token (malformed) rather
  than misreading the ball.
- **Older apps** (before v0.4) ignore `houseRules` and `wall` in match files and would show a
  house-rules match as standard cricket. No released build predates v0.4.
- **Corrections** work on house-rule balls like any other: a corrected wall hit must fit the
  rules. A correction that changes whether someone retired at the cap needs the later
  `newBatter` events to still fit, or it is rejected (`laterEventInvalid`/`newBatterNeeded`).

## Reducer rules for porting

The Swift reducer is `ios/Packages/CRCore/Sources/CRScoring/Reducer.swift`. Per ball, in order:

1. Validate (see `ScoringError`). A ball needs no pending prompt.
2. Team runs `+= batRuns + extraRuns + penalty` (`wideRuns` on a wide, `noBallRuns` on a no-ball).
3. Extras: wide → `wides += penalty + extraRuns`; no-ball → `noBalls += penalty`, `byes += extraRuns`;
   bye → `byes`; leg bye → `legByes`.
4. Striker: `runs += batRuns`; `balls += 1` unless a wide; boundary 4/6 → fours/sixes.
5. Bowler: charged `batRuns` + (wide: `penalty + extraRuns`) + (no-ball: `penalty`); legal ball, wide
   and no-ball counts.
6. Swap ends if `runsRun = (isBoundary ? 0 : batRuns) + extraRuns` is odd.
7. Wicket: team wickets +1, credited to the bowler for bowled/caught/LBW/stumped/hit wicket,
   fall of wicket recorded (score and legal balls after this ball), the dismissed batter's slot
   (after step 6) becomes vacant → prompt `newBatter`.
8. If it was the `ballsPerOver`-th legal ball: maiden check, swap ends, prompt `newBowler`.
9. Innings ends at `playersPerSide − 1` wickets, all overs bowled, target reached (2nd innings),
   a batter needed with nobody left to bat, or `endInnings`.

`newBatter` fills the vacant slot. Prompts are asked batter first, then bowler.

## Golden fixtures

Each file is `{ "description", "match", "then"?, "expected" }`.

- **`then`** (optional) is applied after loading `match`, in order: `{"op":"undo"}` or
  `{"op":"record","event":{…}}`. With `"expectError": "<code>"`, `record` must throw that
  `ScoringError` (by its case name) and leave the events unchanged.
- **`expected`** is compared with a projection of `MatchState`, using the key names in
  `fixture.schema.json`: `prompt` (case name or null), `result` (`MatchResult.text(teams:)` or null),
  `striker`/`nonStriker`/`bowler`, `yetToBat`, `eligibleBowlers`, and per innings `runs`, `wickets`,
  `legalBalls`, `oversText`, `isComplete`, `target`, `runRate`, `requiredRunRate`, `runsNeeded`,
  `extras`, `battingOrder`, `bowlingOrder`, `batting`, `bowling` (`runs` = runs conceded),
  `fallOfWickets`, `overs`; v0.4: `isFreeHit`, `lastManStanding`, and per batting row `retiredAtCap`.

### Matching rules

1. Objects: every key in `expected` must exist in the projection and match; other keys are ignored.
2. `batting` and `bowling` rows are matched by `player` (a fixture may list some rows only).
3. Every other array must have the same length and match element by element.
4. Numbers match within ±0.01; `null` only matches a missing value.
5. The fixture's events must re-encode to exactly the same JSON (canonical encoding).

### Fixtures

| File | Covers |
|---|---|
| `limited-overs-innings-pair` | A full 5-overs-a-side match (the "normal innings pair"): every scorecard line, extras, FoW, over totals, a maiden, won by runs |
| `wides-and-no-balls` | Wides with runs and to the rope, no-balls with bat runs, boundary and byes, stumped off a wide, run out off a no-ball |
| `byes-and-leg-byes` | Byes/leg byes: faced, legal, not charged, odd ones rotate strike |
| `run-out-non-striker` | Non-striker run out after a completed run and for no run; new batter's end |
| `caught-strike-change` | MCC 2022 caught law: new batter on strike mid-over, at the non-striker's end off the last ball |
| `maiden-overs` | Maidens with byes/leg byes; a wide spoils one |
| `all-out` | Both sides all out (4-a-side), run out not credited to the bowler |
| `target-reached-mid-over` | Chase ends off the 2nd ball of an over: "won by 3 wickets (4 balls left)" |
| `tie` | Level scores |
| `consecutive-overs-blocked` | `bowlerCannotBowlConsecutiveOvers` and `bowlerOverLimit` via `then` |
| `undo` | Undo past an over end and a wicket, then re-score |
| `correction-ball-edit` | v0.3: runs, odd-to-even runs (batters keep their ends), who faced, one ball's bowler; a wide in a finished over rejected; undo of a correction |
| `correction-dismissal` | v0.3: remove a wicket (its new batter is dropped), add one with the new batter; `newBatterNeeded` |
| `correction-over-bowler-and-swap` | v0.3: bowler of a whole over, a player replaced after the match; `consecutiveOvers` |
| `box-cricket` | v0.4: the box preset (3 a side): wall runs that don't change strike, roof out caught, a free hit (and the roof not out on one), last man standing to all out at 3 wickets, won by 3 wickets |
| `gully-cricket` | v0.4: gully rules (4 a side): no-balls not re-bowled, retire at 10, a retired batter returning once everyone has batted, last man standing; `bowlerOverLimit` via `then` |

A 50-over match (~800 events) is generated in `CRScoringTests/PerformanceTests` rather than
stored here.

## Deviations/clarifications

Where docs/SCORING.md is silent or ambiguous, the engine does the following (MCC Laws unless noted).

1. **Toss is optional.** `startInnings` is accepted without a toss ("never block the game"). If a
   toss was recorded, the first innings must be batted by the side it implies.
2. **Dismissals off a wide:** stumped, hit wicket (Law 35), run out and obstructing the field.
   §4.2 lists only run out and stumped; MCC Law 21.18 also allows hit wicket and obstructing.
   Off a no-ball: run out and obstructing only (hit the ball twice is not modelled).
3. **No runs with bowled, caught, LBW, stumped or hit wicket** (the ball is dead), and these can't
   come with byes or leg byes. Run out and obstructing keep the runs completed (law 9). Only run
   out, obstructing and retired out can dismiss the non-striker.
4. **Byes/leg byes off a no-ball** (`extraRuns` on a no-ball) go to `Extras.byes` and are not
   charged to the bowler, as §4.3 says (ICC playing conditions). MCC Law 21.10 would score them as
   no-ball extras charged to the bowler. The event can't tell byes from leg byes here.
5. **Units:** `Extras.wides`/`noBalls` are runs; `BowlerLine.wides`/`noBalls` are counts of deliveries.
6. **Run-out end.** The event has no "crossed" flag. The new batter takes the slot the dismissed
   batter held after the completed runs were applied (i.e. as if they hadn't crossed on the
   unfinished run). `swapStrike` corrects it, before or after `newBatter` (it also moves a vacancy).
7. **Retired out** is recorded as a `ball` with a `retiredOut` wicket and no runs or extra. It is a
   dead-ball event, not a delivery: no ball counted, not in any over, not credited to the bowler,
   but it is a wicket with a fall-of-wicket entry. Either batter; also allowed between overs.
8. **Retired hurt** is not out and not a wicket; in V1 the batter can't return. An innings also ends
   when a batter is needed and nobody is left to bat, even below `playersPerSide − 1` wickets.
9. **Mid-over bowler change** (injury or correcting the choice) is a `newBowler` while no prompt is
   pending. Following Law 17.8 (nobody bowls consecutive overs *or parts of them*), anyone who
   delivered a ball in the previous over is blocked. A maiden needs one bowler for the whole
   over. `OverSummary.bowler` is whoever bowled its first ball.
10. **Over limit:** a bowler may take the ball only if balls already bowled + balls left in the
    current over ≤ `maxOversPerBowler × ballsPerOver`.
11. **`endInnings`** closes the first innings (target = runs + 1). In the second innings, before the
    game is decided, it gives `noResult`.
12. **Result text:** "Strikers won by 23 runs", "Titans won by 4 wickets (12 balls left)" (singular
    "1 run", "1 wicket", "1 ball"), "Match tied", "No result". The balls-left note is omitted for a
    last-ball finish. An unknown team ID falls back to the raw ID.
13. **Overs** are numbered from 1; `InningsState.overs` includes the over in progress
    (`isComplete: false`), and an innings can end with a partial over.
14. **Fall of wicket** `ballsIntoInnings` counts legal balls, including the dismissal ball if legal.
15. **Bowling order:** the current bowler has a (zero) line before their first ball; a bowler who
    was replaced before bowling doesn't keep one.
16. **Stats:** batting strike rate on leaderboards uses the same ≥ 3 innings minimum as averages
    (§6 names only averages). Runs/wickets boards list players with at least one batting/bowling
    innings. Ties keep the order of `players`. Economy uses each match's `ballsPerOver`. Best
    figures are exposed as a computed `best: (wickets, runs)?` backed by `bestWickets`/`bestRuns`
    (allowed by §3). Matches whose events don't replay are skipped; unfinished matches count as far
    as they've gone.
17. **§7 "normal T20 innings pair"** is covered by a 5-overs-a-side match so every value can be
    checked by hand; the T20 laws are identical, only longer.
18. **Not modelled in V1:** free hits (except as the v0.4 house rule), penalty runs, Mankad (non-striker run out before delivery,
    which isn't a ball of the over), hit the ball twice, DLS, super overs.

### Additions to the §3 API (no renames)

Computed rather than stored: `BatterLine.isOut/strikeRate`, `BowlerLine.oversText/economy`,
`Extras.total`, `InningsState.oversText/runRate/requiredRunRate`. Added helpers:
`PlayerID/TeamID` `init(_:)`, string literals, `Comparable`; `BallEvent` shorthands (`.dot`, `.runs(n)`,
`.four`, `.six`, `.wide(n)`, `.noBall(bat:boundary:byes:)`, `.byes(n)`, `.legByes(n)`, `.out(kind, batter)`)
and `isLegal`, `isRetirement`, `runsRun`; `MatchEvent.type`; `DismissalKind.creditsBowler`,
`canDismissNonStriker`; `Match.init(…, recording:)`, `team(_:)`, `player(_:)`, `name(of:)`;
`BatterLine.retiredHurt`; `BowlerLine.ballsPerOver`; `OverSummary.isComplete`, `legalBalls`;
`InningsState.ballsPerOver`, `maxLegalBalls`, `ballsRemaining`, `runsNeeded`, `batter(_:)`, `bowler(_:)`;
`MatchState.yetToBat`, `eligibleBowlers`, `currentInnings`, `thisOver`, `isMatchOver`;
`MatchResult.winner`; `ScoringError.code`; `Prompt` raw values; `MatchConfig.ballsPerInnings`;
`BattingCareer.dismissals`; `BowlingCareer.bestWickets`, `bestRuns`, `oversBowled`;
`CareerStats.minimumInnings`, `minimumLegalBalls`; `LeaderboardMetric.higherIsBetter`;
free function `oversText(legalBalls:ballsPerOver:)`.

v0.2: `BallEvent.shot`, `ShotPlacement`, `ShotDistance`, `StrokeType` (named so it doesn't
clash with the analysis contract's `ShotType`), `ShotRegion`, `PlacedShot`, `ShotZones`,
`Match.setShot(_:forEventAt:)`, `Match.placedShots()`, `MatchConfig.ownerAccountID`,
`scorerAccountIDs`, `canScore(accountID:)`, and the share-code types (`SharePayload`,
`ShareCode`, `ShareCodeError`, `TeamShare`, `HandoverInfo`, `TeamImportPlan`).

v0.3: `MatchEvent.correction`, `MatchEvent.isPlay`, `Correction`, `CorrectionEdit`,
`CorrectionRejection` (`code`, `message(names:)`), `ScoringError.invalidCorrection`,
`Match.correct(_:by:byName:at:adding:)`, `corrections`, `currentTeams` (squads after swaps;
`team(_:)` uses it), `deliveries()`, `delivery(at:)`, `Delivery`, `changeLog()`,
`ChangeLogEntry`, `overs(bowledBy:innings:in:)`, `oversPhrase(_:)`, `MatchConfig.canEdit(accountID:)`
(the owner or a scorer), `BallEvent.summary`, `DismissalKind.plainName`.

v0.4: `MatchFormat` (`title`, `preset`), `FormatPreset`, `HouseRules` (`wall(_:)`, `setWall`,
`walls`, `isActive`), `WallRule`, `WallZone`, `MatchConfig.format`, `houseRules`,
`usesHouseRules`, `houseRuleItems`, `houseRulesSummary`, `wallRule(_:)`, `wallBall(_:striker:freeHit:)`,
`overLimitMessage(bowler:)`, `BallEvent.wall`, `BatterLine.retiredAtCap`, `MatchState.isFreeHit`,
`lastManStanding`, `OverSummary.legalBalls` (now stored: counts no-balls that aren't re-bowled),
`StatsFormatFilter`, `CareerStats.batting/bowling/leaderboard(…, filter:)`, `StatsCache` `filter:`.
