# REP

REP's native iOS application is built with SwiftUI in [`Native`](Native/README.md). It works offline, stores data on the iPhone, and uses only local notifications. Its bundle identifier is `com.rep.workout`.

The original PWA remains in this repository as a fallback and as a way to export existing browser data. Native REP imports its version 1 JSON backups.

## Run locally

Requires Node.js 20 or newer.

```sh
npm start
```

Then open `http://127.0.0.1:4173`. `npm test` runs the small built in data model checks.

## Legacy PWA

These instructions are only for the preserved browser version. Native REP does not use Safari or a WebView.

### Install on iPhone

Open the HTTPS app URL in Safari, tap **Share**, choose **Add to Home Screen**, then tap **Add**. Launch REP from the new home screen icon once while online. The service worker caches the complete app shell; subsequent launches and workouts work offline.

## iOS behavior

REP stores rest timers as end timestamps, so remaining time is recalculated after Safari pauses or reloads. iOS can suspend JavaScript and prevent audio or haptics while the app is backgrounded or the screen is locked. The app recognizes an expired timer as soon as it becomes active again. Screen wake lock is requested only when the browser provides the API. Verify audible and haptic alerts on your own iPhone; those capabilities vary by iOS version and power state.

Browser storage is not a permanent backup. Clearing Safari website data or uninstalling the app can remove workouts. Export a JSON backup periodically and before changing devices. All logged weights are in the selected unit; the default is kilograms.
