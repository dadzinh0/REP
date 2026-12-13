# REP native validation status

## V2.2 — validated and released

[Final workflow 49040394901](https://github.com/dadzinh0/REP/actions/runs/49040394901) passed the complete unit and simulator UI suites, Release ARM64 device build, IPA packaging, launch-screen/bundle verification and both artifact uploads.

- Tested/built commit: `7e841f493f0d89bb48b12bb0a433a9494f9b7f30`.
- Public `dadzinh0/REP`, standard `macos-15` runner, Xcode 16.4, iPhone 11 simulator / iOS 18.5.
- **26 unit tests and all 6 UI scenarios passed; zero failures.** No tests were skipped or filtered out.
- GitHub budget, spending limits and billing settings were not changed. The runner remains the standard public-repository runner; artifact retention remains one day.

### Verified behavior and compatibility

The six new unit tests passed: conservative equipment inference/manual overrides; plate visibility rules; zero/custom starting resistance; old version-1 backups without V2.2 fields; Unicode multiline notes through future workouts and backup/restore; preservation of historical session notes and IDs; program-to-active-workout metadata updates; kg/lb resistance conversion; and equipment-independent warm-up/progression behavior. The existing PWA import/re-export, preferences validation, history edit/resume identity, progression, PR/volume, timer scheduling/Low Power Mode and debounced-write tests also passed.

All six end-to-end simulator scenarios passed:

1. Working-weight prefill, calculators, warm-up generation/exclusions and progression settings.
2. Deload requires confirmation; declining preserves the working weight.
3. Equipment: legacy Bench Press infers barbell; choosing dumbbell removes Plates while retaining Warm-up/Progress; Smith machine with 10 kg starting resistance at 50 kg total yields 20 kg per side; Program correction to selectorized machine hides Plates and survives relaunch.
4. One-tap logging, rep correction without keyboard, weight editing, Done/tap/interactive-scroll keyboard dismissal, automatic rest, pause/resume and ±30. Background/relaunch preserves logged values and exact paused countdown; completing rest shows the completed state and hides Pause.
5. Notes created in Workout reopen in Program, remain collapsed on cards, accept additional multiline text without losing original characters, carry into a new workout and survive termination/relaunch.
6. Finish/edit recorded workout, recalculate records/graphs/volume, resume and finish without duplicate history entries.

### Problems resolved during validation

- [49036326104](https://github.com/dadzinh0/REP/actions/runs/49036326104): compilation exposed an invalid SwiftUI Section initializer in the Notes sheet. Corrected to explicit header/content/footer closures; no storage or workout logic changed.
- [49036982269](https://github.com/dadzinh0/REP/actions/runs/49036982269): 26 unit tests and 5 UI scenarios passed. The Notes test incorrectly assumed tapping TextEditor puts its caret at the end. [49038111497](https://github.com/dadzinh0/REP/actions/runs/49038111497) showed that a replacement selection-menu assumption was also unreliable. The test now verifies insertion preserves every original character independently of caret placement, then checks exact saved-text persistence.
- [49039153290](https://github.com/dadzinh0/REP/actions/runs/49039153290): all 32 tests passed, but the existing 12-minute job timeout cancelled the Release build. Increased only the workflow timeout to 20 minutes. The final run repeated all tests and completed the build successfully.

Five workflow executions were used during this validation session. The earlier [private-repository runner block](https://github.com/dadzinh0/REP/actions/runs/49027061861) is resolved by the user's repository visibility change. No budget or visibility setting was modified by this work.

### Delivered V2.2 IPA

[Direct IPA download](https://github.com/dadzinh0/REP/releases/download/v2.2/REP-unsigned-arm64.ipa) · [SHA-256 file](https://github.com/dadzinh0/REP/releases/download/v2.2/REP-unsigned-arm64.ipa.sha256) · [Release](https://github.com/dadzinh0/REP/releases/tag/v2.2).

- Local destination: `C:\Users\dadzie\Documents\REP\REP-unsigned-arm64.ipa`.
- Version **2.2**, build **22**; **718,463 bytes**.
- SHA-256: `3d2c02224ad0fe5cfb5c3979edfbead0ced21cd1f207bae50480412ebc26055c`.
- Independently matched runner shasum, local Node SHA-256, PowerShell Get-FileHash, GitHub Release asset digest and a fresh anonymous download from the published direct URL.
- Compiled `Payload/REP.app/Info.plist`: bundle **`com.rep.workout`**, dictionary-valued **`UILaunchScreen`** (`{"UILaunchScreen":{}}`).
- Compiled executable: **ARM64**, **iOS device platform 2** in `LC_BUILD_VERSION`, not a simulator binary.
- Unsigned for Sideloadly. Install over the existing REP using the same Apple ID and bundle identifier; do not uninstall. The verified V2.2 candidate replaced the prior root IPA only after verification.

[Final simulator evidence](https://github.com/dadzinh0/REP/actions/runs/49040394901/artifacts/16645651650) is also retained locally under `Native/build/v22-final-test-evidence`, including the xcresult and exported screenshots. The preceding all-pass test evidence is under `Native/build/v22-passed-test-evidence`; initial failure evidence is under `Native/build/v22-first-test-evidence`. Smith calculator and multiline Notes screenshots were visually inspected. GitHub Actions artifacts expire after one day; the Release IPA is a separate published asset.

### Remaining physical-device checks

No simulator/build blocker remains. Physical iPhone 11 / iOS 18.1.1 testing is still needed for the Sideloadly update over the installed app with the user's real database, locked-device notification delivery/sound under actual permissions/Focus settings, touch comfort/accessibility and long-duration battery behavior. No physical-device result is claimed by the simulator pass. Existing timer notification implementation, energy optimizations, offline storage and backup schema version are unchanged.

## Previous validated V2.1 release

## Release completed

[Workflow run 48928674037](https://github.com/dadzinh0/REP/actions/runs/48928674037) passed the corrected simulator suite, Release ARM64 build, packaging and IPA verification.

- Tested/built commit: `b290a6d89993cf530763f985d571ebe7c9d0e5c1`.
- Environment: public `dadzinh0/REP`, existing standard `macos-15` runner, Xcode 16.4.
- One workflow execution was needed this turn. No application, design, feature or workflow changes were needed. The corrected downward-drag test from `ac2d867` passed as committed.
- GitHub spending limits, budgets and payment settings were not modified.

## Actual simulator results

**iPhone 11 simulator / iOS 18.5: 20 unit tests and all 4 UI scenarios passed, zero failures.**

1. Calculators/progression: weight prefill and automatic progression, plate output, warm-up generation, working-set exclusions, progression off/on, editing an increment and verifying it after reopening the sheet.
2. Deload: declining preserves weights; confirmation changes pending working sets.
3. Logging/keyboard/lifecycle/timer: one-tap completion, repeated-tap correction, rep −/+, pause/+30/−30, text selection/replacement, keyboard Done, value preservation, heading tap dismissal and the corrected downward drag all passed. Background/relaunch preserved logged reps, the edited 55 kg weight, paused state and exact paused countdown. Resuming rest and reducing it to zero produced Rest complete and removed Pause.
4. Complete workout/history: log three sets, save, edit recorded weights/reps, recalculate PR/chart, select graph range, inspect weekly volume, resume, correct reps and re-save with no duplicate history row.

The device build ran only after the complete test gate passed. All Release, package, verification and artifact-upload steps succeeded.

## Delivered IPA

Local destination: `C:\Users\dadzie\Documents\REP\REP-unsigned-arm64.ipa`.

- Size: **662,567 bytes**.
- SHA-256: `812591b3eb15d281d7705beb2171d69d5044a6a2a12dbf1007917bd6a7cfe7ca`.
- Checksum independently matched the runner packaging output, local Node SHA-256 and PowerShell Get-FileHash after download.
- The downloaded IPA's compiled `Payload/REP.app/Info.plist` contains **`com.rep.workout`** and a dictionary-valued **`UILaunchScreen`** entry. Its compiled launch-screen value is `{"UILaunchScreen":{}}`, matching the existing generated configuration.
- The executable is **ARM64** (`CPU_TYPE_ARM64`) with **iOS device platform 2** in `LC_BUILD_VERSION`.
- The IPA is unsigned for the existing Sideloadly signing method.

[IPA artifact](https://github.com/dadzinh0/REP/actions/runs/48928674037/artifacts/16597077067).

The wrapper ZIP and extracted candidate remain under ignored `Native/build/final-*` paths. The verified candidate replaced the previous IPA at the existing destination after passing local bundle, launch-screen and architecture checks.

## Evidence

[Simulator evidence artifact](https://github.com/dadzinh0/REP/actions/runs/48928674037/artifacts/16597346724).

Raw xcresult data and exported PNGs were downloaded to `Native/build/final-test-evidence`. Readable screenshot copies are in `Native/build/reviewed-screenshots`; earlier raw evidence remains in the `ux-*-evidence` folders. GitHub artifacts expire after one day; local copies remain in this workspace.

Screenshots cover logging, keyboard/sticky timer, warm-up preview, plate output, progression settings, history editing and graphs/volume. Edited history shows 70 kg × 9, maximum weight 70 kg, estimated 1RM 91 kg, and the expected totals of 6 sets, 59 reps and 3,130 kg·reps across two sessions.

## Remaining physical-device checks

The simulator/build release gate is complete. Install over REP with the same Sideloadly Apple ID and bundle identifier, without uninstalling.

Physical iPhone 11 / iOS 18.1.1 checks remain: locked-device notification delivery/sound under actual permissions and Focus settings, touch comfort, Dynamic Type/VoiceOver and long-duration battery behavior. Simulator iOS 18.5 does not establish those hardware-specific behaviors.

## Previous blocker — resolved

The [previous run](https://github.com/dadzinh0/REP/actions/runs/48927838590) was blocked while REP was private because the account's included compute was exhausted and its $0 Actions budget blocked paid usage. After the user made REP public, the unchanged standard macOS workflow ran successfully. No billing setting was changed.

Existing data paths, backup compatibility, three tabs, offline functionality and energy controls are preserved. The implementation audit remains in `UX-AUDIT.md`.

## V2.2.1 decimal-input and recovery validation

[Workflow run 49050763054](https://github.com/dadzinh0/REP/actions/runs/49050763054) passed all **29 unit tests** and **6 simulator UI scenarios**, then compiled and packaged the Release ARM64 device IPA. Tested commit: `1cdee8baca1f6cc2fab70b1664503c68955e5bd5`.

- Regression coverage accepts decimal comma and decimal point input, preserves incomplete editing strings without rejecting the full backup, and migrates a comma-decimal weight to a dot-decimal number. The migration test checks IDs, history and preferences.
- The attached local backup was parsed and inspected without modification. It contains 3 programs (day counts 1, 4, 1), 1 completed workout with 6 exercises, 6 active-workout exercises, and 10 preference keys. All IDs and records were preserved in structural comparison. The attached file itself already stores the specified Overhead Triceps Extension value as `7.5`; a separate in-memory copy changed only that field to `7,5` to exercise automatic normalization back to `7.5`. The user's JSON was not added to Git or uploaded as a workflow artifact.
- Release asset metadata confirms 731,907 bytes and SHA-256 `4209383b7a6da24964d02259de00ac5b2d92495a91efc91342857505f928fa72`. Compiled Info.plist confirms bundle `com.rep.workout` and a generated native launch screen; executable is ARM64/iOS device. The unsigned IPA is for the existing Sideloadly signing path.
- Direct IPA: [REP-2.2.1-unsigned-arm64.ipa](https://github.com/dadzinh0/REP/releases/download/v2.2.1/REP-2.2.1-unsigned-arm64.ipa) · [Release page](https://github.com/dadzinh0/REP/releases/tag/v2.2.1).
- Local copy: `C:\Users\dadzie\Documents\REP\REP-2.2.1-unsigned-arm64.ipa`.

The app writes canonical valid numeric values, accepts both decimal separators and leaves incomplete user-entered text available for continued editing without invalidating the save. On-device update/install validation against the user's actual container remains a physical-device check; simulator migration/regression and Release build validation passed. GitHub spending limits were not changed.

## V2.3 — quick weights and equipment (2026-12-13)

[Final workflow 49056729716](https://github.com/dadzinh0/REP/actions/runs/49056729716), tested commit `febf6f0aa7c299afbd77508ecfc22c76d3e584a3`: **32 unit tests and all 7 iPhone 11 simulator UI scenarios passed**, followed by successful Release ARM64 build and packaging. Existing standard public macOS runner and GitHub budget/settings were unchanged.

Changes include direct minus/plus weight controls, discrete available-weight selection, configurable loadable EZ/fixed barbell/weighted bodyweight categories, and equipment defaults that can be explicitly selected without replacing existing increments. Program and Workout equipment settings persist through backups and reopening. Confirmed gym mappings apply once to existing unconfigured exercise definitions, separately from general inference; manual equipment wins. Working weights and set records are not changed by this metadata migration. Plate calculator visibility follows equipment type. Existing names, including Seated Calf Raise, remain unchanged.

Validation covered comma/point and incomplete numeric input, recovery/raw export, equipment defaults/inference/manual overrides, persistence, backups, rapid adjustments, pending-set application without changing completed sets, timer independence, notes, progression/deload, history editing/resumption and charts/volume. UI evidence includes quick adjustments surviving immediate termination and reopening with an unchanged paused countdown. The exported iPhone 11 quick-weight screenshot was visually inspected for alignment and available width.

Two earlier runs exposed a test fixture indexing the empty starter program, unreliable simulator text entry in the Notes test, and a genuine lost quick adjustment when termination preceded the existing 400 ms text debounce. The fixture now locates the intended exercise; Notes input is entered character by character and checked before saving. Quick-button adjustments now flush immediately, while manual text entry keeps its debounce. The final complete suite passed after these corrections. No production Notes behavior was changed.

Delivery: [direct IPA](https://github.com/dadzinh0/REP/releases/download/v2.3/REP-2.3-unsigned-arm64.ipa) · [release v2.3](https://github.com/dadzinh0/REP/releases/tag/v2.3).

- Version **2.3**, build **24**, **750,598 bytes**; bundle **com.rep.workout**.
- SHA-256: `14e5046adcdbe4f0a2171317051bfeb98fcef885421b9bbd639bb2f050cddbc3`.
- Runner, local verified IPA, Release asset digest and a fresh anonymous download all match.
- Compiled Info.plist contains dictionary-valued UILaunchScreen; executable is thin ARM64 with iOS device platform 2.
- Local copies: `REP-2.3-unsigned-arm64.ipa` and the existing `REP-unsigned-arm64.ipa` destination. Simulator evidence retained under ignored `Native/build/v23-evidence`.
- Personal JSON remained local and was not committed or uploaded. No personal backup was used as a public workflow artifact.

Install using the same Sideloadly Apple ID and bundle settings over the existing installation, without uninstalling. Physical iPhone installation/container continuity, locked-device notification delivery under actual permissions/Focus settings and extended battery behavior remain hardware checks. No physical-device result is claimed.

## V2.3.1 — verified UX hotfix (2026-12-13)

[Final workflow 49066836653](https://github.com/dadzinh0/REP/actions/runs/49066836653), tested source `852ae4b9cc07a21d4d5a147a5b3ae5b8f143c91f`: **35 unit tests and all 11 iPhone 11 simulator UI scenarios passed**, then Release ARM64 build, packaging and launch-screen/bundle checks passed. Native list rows provide swipe actions with stable set IDs. The app retains three tabs and the existing data/backup schema.

### Problems found and corrections

- Weight targets were 28 points wide; rep targets were 32. All adjustment controls are now at least 44 by 44 points with larger symbols. A simulator test reproduced four rapid SwiftUI taps registering only three changes. Workout adjustments now use native UIButton touch-up-inside events with selection haptics. The real UI tests verify four rapid taps, exact resulting values, edge touches, target bounds and persistence after immediate termination.
- Clear set was attached to the completion button rather than the stable row; outside-tap observation was always active, and clearing also reset entered reps to the lower target. Row context actions now resolve the current set by ID, independently of the completion button's disabled state. Outside-tap observation is restricted to active text focus and excludes controls/accessibility buttons. Clear changes only completion state, preserves weight/reps/IDs, immediately persists, and cancels only the owning timer/notification. The actual long-press circle menu was exercised while the keyboard was open, followed by clearing, relaunch, re-logging and clearing a different set with an unchanged paused timer.
- Set removal previously left its timer behind and had no active-workout UI. Native swipe-left and long-press deletion now work. Pending deletion is immediate; logged/failed sets require a native alert. A confirmation-dialog transition from a closing context menu was intermittently ineffective; the native alert passed the final actual interaction tests, including cancellation and confirmation. Working-set count/numbering update without editing the program. Warm-up removal preserves working-set targets. Legacy timers are associated with their remaining set ID before renumbering; unrelated timers retain their deadline/paused remainder.
- Native swipe buttons require automatic styling; an inherited plain style initially prevented revealing them. The action has explicit automatic styling, with full-swipe disabled to prevent accidental deletion.
- Simulator keyboard-drag tests now target the native collection view. A timer snapshot comparison was corrected to use sorted JSON keys; no production timer values were changed for that test correction.
- Screenshot review prompted a stable root container and removal of a custom top-content margin so native navigation safe areas are respected. Navigation-menu access after active-workout relaunch is verified with a real coordinate touch and the resulting theme menu. A nested SwiftUI Menu accessibility button can report isHittable=false despite receiving that touch; the test checks actual behavior. Final screenshots show the navigation bar and all adjustment controls correctly positioned.

### Validation scope

The complete previous regression suite passed: equipment/increments/available weights, persistent notes, calculators, progression/deload, history editing/resumption, records/volume, decimal-comma/point and incomplete input, recovery/raw export, backups, keyboard dismissal, rest timer lifecycle and energy schedule. Additional unit tests verify preserved values, pending status, zero cleared-set volume/progression contribution, unchanged program targets, rapid exact adjustments, and modern/legacy/warm-up timer ownership. UI tests exercise the actual context menus, swipe actions, alert cancellation/confirmation, correct completed/planned counts, re-logging and immediate termination/reopening. No personal JSON was committed or uploaded. Native model/backup decoder files were not changed by this hotfix.

### Delivered IPA

[Direct IPA download](https://github.com/dadzinh0/REP/releases/download/v2.3.1/REP-2.3.1-unsigned-arm64.ipa) · [Release v2.3.1](https://github.com/dadzinh0/REP/releases/tag/v2.3.1).

- Version **2.3.1**, build **25**; **797,283 bytes**.
- SHA-256: `a346af0351e643c3f6328ce08d6e1ea07b17a57ba53088b7762c2389418578c3`.
- Runner checksum, local verification, Release asset digest and fresh anonymous download all match.
- Compiled bundle **com.rep.workout**, dictionary-valued native UILaunchScreen, thin ARM64 executable with iOS device platform 2.
- Local destinations: `REP-2.3.1-unsigned-arm64.ipa` and the existing `REP-unsigned-arm64.ipa`.
- Final xcresult/screenshots retained under ignored `Native/build/v231-delivery-evidence`. Earlier candidates were withheld until the final complete suite and visual checks passed. One superseded workflow was cancelled early; all runs used the existing standard public macOS runner. GitHub budget, spending limits and workflow billing configuration were not changed.

Install over REP using the same Sideloadly Apple ID and bundle settings; do not uninstall. Physical iPhone haptic feel, locked-device notification delivery under actual permissions/Focus settings and extended battery behavior remain hardware checks. Simulator validation does not claim those physical-device results.
