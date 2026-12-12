# REP V2 interaction audit

This pass modifies the existing native implementation. Reference material was read before edits, including the official logging animations and graph screenshot in a browser.

## Reference and scope

- [App overview and visual examples](https://stronglifts.com/app/)
- [Help center](https://support.stronglifts.com/)
- [Set logging](https://support.stronglifts.com/article/212-log-sets)
- [Progression and deload](https://support.stronglifts.com/article/71-progression)
- [Warm-ups](https://support.stronglifts.com/article/87-warmup)
- [Weight management](https://support.stronglifts.com/article/8-change-weight)
- [History](https://support.stronglifts.com/article/72-history)
- [Graphs](https://support.stronglifts.com/article/89-graphs)
- [Timer](https://support.stronglifts.com/article/39-timer)

The reference interaction is one tap to log, subsequent taps to correct reps, automatic rest, and weights/settings available next to the exercise. REP retains its own cards, red identity, adjustable rep ranges and three tabs. It does not copy the reference's fixed 5x5 progression, extra tabs, notification actions, Watch integration, Lock Screen countdowns or subscription features.

## Findings across all ten features

| Feature | Specific finding in V2 | Correction or verified behavior |
| --- | --- | --- |
| Single-tap logging | First tap worked, but a second tap unlogged the set and cancelled rest. Rep targets reset to the lower bound every session. Zero-rep attempts were impossible. | Circle shows actual logged reps. First tap logs the prefilled reps; subsequent taps decrement to zero, then clear. −/+ and manual editing remain. Rep corrections preserve the rest deadline. Previous in-range reps prefill unless a weight increase resets to the lower target. |
| Previous weights and progression | Latest empty/skipped sessions could obscure usable prior weights. Progression was off by default but its switch was buried in a Program menu. No explanation appeared at the exercise. | Prefill searches backwards for usable logged working weights and falls back for missing set weights. Direct Progress control exposes the existing opt-in toggle and exercise increment. Explanations state the upper-rep requirement and next increase. |
| Deload | Partial sessions with blank unlogged weights could prevent a recommendation. Global settings were difficult to discover and the difference between being inside a rep range and failing was unclear. | Evaluate attempted sets at the same load, count missing planned sets, and ignore sessions without attempts. Suggest only before that exercise is logged. Explain lower-target failures versus normal rep-range progress. Apply still requires confirmation and changes only pending working sets. |
| Warm-up calculator | Hidden under an ellipsis and a disclosure, below controls. Add required another confirmation and the user could remain on the sheet without seeing sets added. Custom percentages could produce descending loads. | Direct Warm-up action opens the preview first. Customize is secondary. Add explicitly adds/replaces pending warm-ups, preserves logged ones and returns to the workout. Generated loads are sorted ascending. All warm-ups remain excluded from progression/records/working volume. |
| Plate calculator | Output appeared only after scrolling through the inventory and pressing Calculate. The working-weight starting point could be an already logged set. | Direct Plates action calculates on opening, shows per-side plates first and starts with a pending working weight. Bar/inventory controls are secondary. Explicit recalculation remains after edits; no polling is introduced. |
| Edit completed workouts | Draft/save behavior existed, but correcting recorded reps still required a keyboard. Converting warm-ups could exceed the allowed working-set count. | Add −/+ controls in history editing. Guard the working-set limit before saving. Existing draft Cancel/Save behavior and atomic history replacement remain. |
| Resume finished workouts | Data replacement by ID already existed, but the user stayed on History after reopening a session. | After dismissing the history sheet, select Workout. Retain all sets and the original saved recovery copy. Finish replaces by ID; discard preserves the original. Another active session still blocks resume. |
| Personal records | Positive reps on legacy sets marked failed were excluded even though those reps were performed. Entry point was an unlabeled toolbar icon. | Count actual positive reps from completed/failed working sets. Zero-rep attempts do not produce lifted-weight or e1RM records. Add a labeled Records & volume entry in History. Existing unit conversion and warm-up exclusions remain. |
| Progression graphs | Same failed-set exclusion affected graph data. The range selector was a menu below explanatory text. | Plot actual positive-rep working sets, including legacy failed statuses. Make the range control native segmented selection. Continue using a snapshot when opened, with no timer-driven recalculation. |
| Volume statistics | Failed positive-rep sets were omitted. Weeks could be created from pending/warm-up rows alone. | Aggregate logged working attempts with their actual reps/load; zero-rep attempts count as attempted sets with zero reps/load. Do not create weeks from unlogged or warm-up rows. Preserve explicit known-load versus unavailable-load labels, unit conversion and assigned muscle groups. |

## Timer and data safeguards

Repeated set taps and −/+ corrections do not reset or cancel another set's timer. New timers identify their source set. Clearing a set clears only its own rest. +30 after an expired rest starts from now, rather than adding to a stale past deadline. Native notification requests/cancellations are serialized, preventing old async operations from overwriting newer requests.

REP still uses end timestamps, a finite foreground-only countdown schedule, reduced Low Power Mode cadence, debounced typing with lifecycle/critical flushes, normal auto-lock and no background execution entitlement. No new external dependencies or services are introduced. Bundle ID remains `com.rep.workout`; optional source-set metadata is backward compatible with existing v1 backups.

## Verification

Unit regression tests cover progression at configurable upper targets, lower-target failure rules, manual weight override, deload opt-in/confirmation logic, warm-up exclusions, bounded plate inventories, units, history replacement, source-derived records/volume, repeated taps, zero-rep attempts and prefill after an empty session.

XCUITest runs real views on an iPhone 11 simulator (iOS 18.5), not a web approximation. Four end-to-end scenarios exercise:

1. Prefill → one-tap logging → repeated-tap correction → −/+ correction → pause/+30/−30 → keyboard editing → background/relaunch persistence → resume/completion.
2. Successful-history progression → direct plate calculation → warm-up generation → unchanged working-set totals → reachable progression settings.
3. Deload suggestion → decline → unchanged weights → confirm → reduced pending weights.
4. Full three-set workout → save → edit historical load/reps → records/graph/range views → resume → correct reps → re-save without a duplicate history entry.

Each scenario uses isolated simulator-only Debug fixtures. Production data paths and the delivered Release app do not include that fixture mechanism. UI test screenshot attachments and raw xcresult evidence are retained as a one-day private Actions artifact.

Physical-device checks still required: notification delivery/sound with the phone locked and the user's permission/Focus configuration, haptics/touch comfort on hardware, large Dynamic Type/VoiceOver, and long-duration battery behavior. Simulator UI evidence does not establish those hardware behaviors. Legacy data without unit/load-type metadata cannot recover information that was never recorded; existing fallback rules remain documented in README.

### Additional issues found by UI testing

The simulator tests uncovered a focus conflict that unit tests could not: an ancestor simultaneous tap gesture dismissed the keyboard during native double-tap selection. An additional UI run showed that a full-card background recognizer could also intercept rep buttons. Dismissal now uses a non-cancelling native observer that rejects text-input/control touches and allows simultaneous gestures, plus the explicit workout-heading action. It is a small UIKit gesture bridge; focus state and scrolling remain in SwiftUI. UI scenarios explicitly verify Done, non-input taps and interactive drag dismissal.

A progression-switch tap also failed its UI acceptance check. Progression/deload rows now expose a bounded native switch separately from the label, with an explicit label action. UI tests exercise off/on changes and increment persistence after closing and reopening the sheet.

The first UI run also caught test-harness assumptions: deleting at a centered field's insertion point could prepend rather than replace text, and SwiftUI's LabeledContent combined the PR label/value into one accessible element. The harness now uses native text selection and verifies the combined record value, retaining the actual numerical assertions.
