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
