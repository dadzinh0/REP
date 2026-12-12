# REP native validation status

## V2.2 — implementation complete; validation blocked

V2.2 adds equipment-aware plate loading and persistent exercise instructions. Six targeted unit tests and two simulator UI scenarios were added alongside the existing regression suite. They cover equipment inference/manual correction, calculator visibility, custom/zero starting resistance, unit conversion, notes from Workout and Program, future sessions, backup/restore, and preservation of historical session notes.

The [V2.2 workflow attempt](https://github.com/dadzinh0/REP/actions/runs/49027061861) was rejected before a runner started. GitHub currently reports `dadzinh0/REP` as **private**. Its check annotation states: “The job was not started because recent account payments have failed or your spending limit needs to be increased.” No spending limit, billing setting or repository visibility was changed.

**No V2.2 test or compilation result is available yet.** The intended suite now contains 26 unit tests and 6 UI scenarios; these counts describe tests added, not successful executions. The implementation and tests are pushed, awaiting an available runner. The local root IPA remains the validated V2.1 release documented below and must not be presented as V2.2.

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
