# REP UX validation status — 12 December 2026

## Delivery blocker

No updated device IPA was produced for this pass. The root `REP-unsigned-arm64.ipa` remains the previously delivered V2 build and must not be described as containing these corrections.

GitHub refused to start [the final rerun](https://github.com/dadzinh0/REP/actions/runs/48927838590) before assigning a runner. The check annotation reports that recent payments or the spending limit prevented execution. Read-only inspection of the account's billing overview confirmed the actual condition: **$12.00 used / $12.00 included compute**, with **$0 billable usage**. Actions storage was 0.1 GB of 0.5 GB. The **$0.00 Actions budget remains Usage blocked**. No budget, billing setting or payment method was changed.

The current month's included compute is exhausted across the account. Further hosted macOS testing/building is blocked until included compute is available again. Windows has no local Xcode/iOS toolchain. The workflow retains its test gate, manual trigger, private repository, 12-minute timeout and one-day artifact retention.

## Actual results

Latest app code tested: `5b3b1d47e1fd212fc8e262a9a9d82b9c7f4d866e`.

[Last executed simulator run](https://github.com/dadzinh0/REP/actions/runs/48927356504), on **iPhone 11 simulator / iOS 18.5**:

- **20 unit tests passed**.
- **3 of 4 UI scenarios passed**:
  - Calculators and progression reachable: plate output, warm-up generation, working-set exclusions, progression off/on, editing the increment and verifying it after reopening the sheet.
  - Deload confirmation: decline preserves the weight; confirmation changes pending sets.
  - Complete workout/history lifecycle: three sets, save, edit recorded weight/reps, recalculate PR/chart, select graph range, inspect weekly volume, resume, correct reps, re-save with no duplicate history row.
- The remaining logging/lifecycle UI scenario passed one-tap completion, repeated-tap correction, −/+ correction, pause/+30/−30, native text selection and replacement, keyboard Done, value preservation and tapping the heading to dismiss the keyboard.
- That scenario then failed its interactive-dismissal assertion after an **upward** swipe. Native interactive keyboard dismissal needs a downward drag. The test was corrected in `ac2d867addfda86eb732dec145265d4311a26116` to drag downward from the scroll view through the keyboard. **The corrected test has not run** because GitHub blocked the next job. Its subsequent background/relaunch and timer-completion assertions are also outstanding. These must not be reported as passed.
- The simulator app and UI test target compiled successfully. The workflow correctly withheld the Release ARM64 device build and IPA packaging when the UI suite failed.

## Visual review

Exported simulator PNG attachments were inspected, including normal logging, keyboard with sticky rest timer, warm-up preview, plate output, progression settings, history editing and graphs/weekly volume. The edited history data showed 70 kg × 9, maximum weight 70 kg, estimated 1RM 91 kg, and the expected weekly totals of 6 sets, 59 reps and 3,130 kg·reps across two sessions.

Raw downloaded evidence is retained locally under ignored `Native/build/ux-*-evidence` directories. Latest reviewed screenshots are copied into `Native/build/reviewed-screenshots`. Private Actions artifacts expire after one day; local copies remain in this workspace.

## Remaining checks before release

1. Run the corrected complete UI suite without failures when free included compute is available.
2. Run the gated Release ARM64 build, verify the packaged launch-screen entry and `com.rep.workout`, download the new artifact and calculate its checksum.
3. Update the installed REP using the same Sideloadly Apple ID and bundle identifier, without uninstalling.
4. On the physical iPhone 11 / iOS 18.1.1: verify locked-device notification delivery/sound under actual permissions and Focus settings, touch comfort, Dynamic Type/VoiceOver, and long-duration battery behavior. Simulator iOS 18.5 does not establish those hardware-specific behaviors.

Implementation details, all-ten-feature findings and official reference links are in `UX-AUDIT.md`. Existing data paths, v1 backup compatibility, three main tabs, offline operation and energy controls remain in place.
