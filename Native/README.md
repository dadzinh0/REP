# REP for iOS

REP is a small, offline SwiftUI workout tracker for iOS 18 and later. It has three tabs: Workout, Program, and History. Workout data is stored as JSON in the app's Application Support directory. Rest completion uses local notifications; no account, backend, analytics, or network access is used.

## Build and test

The private repository's **Build unsigned iOS IPA** workflow runs the backup/text-import unit tests on an iOS simulator, builds for ARM64 iPhone hardware, and creates `REP-unsigned-arm64.ipa`. Dispatch it manually from GitHub Actions. The IPA is retained as an Actions artifact for one day. Bundle ID remains `com.rep.workout` for updates.

GitHub Actions is protected by the account's $0 budget with usage blocking. macOS work consumes the GitHub Free included compute allowance; the budget blocks paid overage. Do not raise or remove the budget.

## Install or update with Sideloadly on Windows

1. Download the latest `REP-unsigned-arm64.ipa` from the successful workflow run (or use the delivered local IPA).
2. Open Sideloadly, connect and unlock the iPhone, select the device, then drag the IPA into the IPA field.
3. Sign with the same Apple ID used for the existing REP install. Keep bundle ID `com.rep.workout`; don't uninstall the current app. Start sideloading to overwrite it and retain its local data. Enable automatic refresh if you use that option.
4. Launch REP. If prompted, enable Developer Mode and trust the developer profile in iOS Settings.
5. For PWA data, first export the current REP JSON backup from the PWA. In native REP, open **Program → ⋯ → Restore backup**, select the JSON file, and confirm replacement.

Free Apple ID signing lasts seven days. Sideloadly can refresh before expiry when the PC and iPhone reconnect by USB or configured Wi-Fi. It also has Apple's three-active-app free signing limit. The same Apple ID and bundle ID are required to overwrite an existing sideloaded copy without deleting its local app data.

## Plain-text program format

Use `Program:` and `Day:` headings. Each exercise line is `Exercise name | sets x reps | rest seconds`:

```text
Program: Upper Lower
Day: Upper
Bench Press | 3 x 6–8 | 150
Row | 3 x 8–12 | 120
Day: Lower
Squat | 3 x 5 | 180
```

The original PWA files remain at the repository root as a fallback and as the source of compatible JSON backups. Native REP never reads Safari storage directly; transfer data with the PWA's JSON export and native restore.

## Training tools

### V2.4 preview

V2.4 remains a development preview for user review; it is not an official release. See [DESIGN.md](DESIGN.md) for the native visual system and [V2.4-VALIDATION.md](V2.4-VALIDATION.md) for the validation gate and delivery evidence location. The manual workflow on `develop/v2.4` uses a standard macOS runner, discovers an installed iOS 18+ runtime for iPhone 11, and packages a separately named preview artifact. It does not publish a release or overwrite the local stable IPA.

Smart inline suggestions default on under Training options; existing automatic double-progression and legacy deload preferences retain their saved values. Apply a suggestion to change remaining working sets, or keep the previous weight. Manual changes take precedence. Missing logs and skipped sets do not mean failure. Configurable return advice describes a logging gap and suggests considering lower load and volume. New load adjustments, suggestions and warm-ups use equipment-specific minimums and available loads; configure per-exercise resistance for different bars or gyms. History is preserved. Presets offer 17 kg and 20 kg bars alongside custom resistance.

The following describes the retained earlier training tools; V2.4's inline suggestions are independent of the opt-in automatic progression preference.

The three tabs remain Workout, Program and History. New training options are opt-in under **Program → ⋯ → Training options**. Double progression and deload suggestions both default to off. Configure each exercise's weight increment in its existing editor. New sessions prefill the previous weights and the lower end of the rep target. Use −/+ next to reps, tap the circle to complete a set and start rest, or tap a number for manual editing. Clearing reps still prevents completion.

Double progression applies the configured increment to the next session when all previous working sets reached the current upper target at the same weight. Mixed-load sessions do not automatically increase. Deload suggestions require consecutive, fully logged comparable sessions at the same weight missing the lower rep target. They only change remaining pending working sets after confirmation. Individual edits and the exercise menu's working-weight override always remain available.

Each Workout exercise's **⋯** opens the working-weight override, warm-up calculator, plate calculator and records. Warm-up percentages, reps and rounding are customizable; pending warm-ups can be replaced without removing logged warm-ups. Warm-ups never contribute to working-set counts, progression, records or volume. Plate inventories are finite pairs, maintained separately for kg and lb. The calculator returns a symmetric load at or below target and explicitly reports any shortfall. Calculations run only on request.

**History → chart button** opens records, native Swift Charts with 30-day/90-day/year/all ranges, and weekly/exercise/muscle volumes. Records use completed working sets. Repetition records include an all-time maximum and best reps at each load. Estimated 1RM uses Epley for 2–12 reps and logged weight for singles; it is an estimate, not a measured maximum. Assisted and bodyweight loads are excluded from weight records, weight charts and volume load. Rep and set counts still apply. Missing weights contribute sets/reps but no volume load. Muscle volume uses the assigned group; unassigned groups stay unassigned.

Open a saved workout to edit weights, reps, statuses or sets, or resume it in Workout. Edits are drafts until Save and update records/graphs/volume from the source sets. Resuming keeps the original history entry as a recovery copy; Finish replaces that entry by ID, and Discard preserves it. Resume is unavailable while another workout is active. Resumed duration adds the new session time rather than the interval between sessions.

Backups remain REP v1 JSON with optional training settings and per-session units. Old PWA/native backups load with advanced features off. Old sessions without unit metadata use the backup's weight unit; changing units stamps these sessions before conversion. Old sessions without load-type metadata are treated as weighted because their historical load type cannot be recovered reliably. Restored legacy data cannot reconstruct units or muscle assignments that were never recorded. New metadata may be discarded if a new backup is round-tripped through the old PWA; keep native exports for full fidelity.

Energy behavior is retained: finite foreground countdown schedule, Low Power Mode cadence, timestamp-based notifications, debounced text persistence with critical/background flush, normal auto-lock and no background execution. Charts use a snapshot when opened and do not poll.

### Release verification

The native suite covers backup compatibility, rep completion guards, countdown schedules, debounced saves, progression, opt-in deloads, warm-up exclusions, finite plate inventories, unit conversion, edits, resume identity and recalculated records/volume. The workflow also verifies the packaged launch screen and `com.rep.workout` bundle identifier. Windows cannot run an interactive iOS simulator; physical iPhone tests remain necessary for rep controls with the keyboard, draft editing, swipe gestures, calculator sheets, VoiceOver/Dynamic Type, chart readability, background/locked-device rest notifications and extended battery behavior.

## Current set interaction

The set circle now shows its actual logged reps. Tap once to log a normal set and start rest. Further taps lower the logged reps to zero; one more tap clears the set. Repetition corrections do not restart rest. The existing −/+ buttons also adjust reps without opening the keyboard, including in history editing. Long-press the circle to clear the set directly. Empty reps still prevent logging; a deliberate numeric zero records a failed attempt. Previous in-range reps carry forward, and increasing the working weight resets the suggested reps to the lower target.

Warm-up, Plates and Progress are direct actions on each exercise card. The tools sheet shows results before customization. Progress exposes the optional global progression/deload switches and the selected exercise's increment. History has a labeled Records & volume entry; resuming switches to Workout after the history sheet closes. Full audit findings, reference links and validation scope are in `UX-AUDIT.md`.

## V2.2 equipment and exercise notes

Each exercise now has an equipment type. Recognizable old exercise names infer a type automatically; ambiguous machine names use Other. Override the type in the Program exercise editor, or in Workout via the exercise's tools → Weight → Equipment. Equipment does not change the exercise's existing weighted/bodyweight/assisted load setting or progression rules.

Plates is available only for barbell, Smith machine and plate-loaded machine equipment. Dumbbell, selectorized machine, cable, bodyweight and Other omit it both on the card and in the tools picker. Set a custom starting resistance for each loadable exercise when needed. A barbell defaults to the configured bar weight; Smith/plate-loaded machines default to zero until overridden, since unloaded resistance varies. Enter total working resistance including the starting resistance. The calculator subtracts that resistance before splitting the remaining load between both sides. kg/lb changes convert configured starting resistance with the exercise's other weight settings.

Notes is a discreet button on each Workout exercise card and beside each Program exercise. It opens a multiline editor; tap Save to persist instructions such as machine settings, seat height, bench angle, grip or technique. Notes stay collapsed on cards and carry into later workouts. Program and active-workout instructions stay in sync. Historical session notes are separate and preserved. New v1 backups include equipment, starting resistance and persistent instructions; old backups default to inferred equipment and empty instructions.
