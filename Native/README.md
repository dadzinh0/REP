# REP native iOS pipeline check

This is the first native milestone: a minimal SwiftUI launch screen packaged for a physical ARM64 iPhone. It intentionally lives beside the existing PWA; it does not read, change, or migrate browser data.

## Build

The GitHub Actions workflow **Build unsigned iOS IPA** is manual only. It generates an Xcode project, builds for iOS 18+ without a signing identity, packages `Payload/REP.app` into a standard IPA, and keeps the artifact for one day.

The IPA is unsigned. On Windows:

1. Install the current iTunes and iCloud releases directly from Apple (not the Microsoft Store), then install AltServer from [AltStore's official Windows guide](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows).
2. Run AltServer as administrator. Connect the iPhone by USB, unlock it, accept **Trust This Computer**, and select the phone from AltServer's **Install AltStore** menu. Enter your Apple ID in AltServer; AltStore says those credentials are sent to Apple.
3. On iPhone, trust the Apple ID developer profile under **Settings → General → VPN & Device Management**. Enable **Settings → Privacy & Security → Developer Mode** if prompted.
4. Download the IPA artifact from the private repository's Actions run. In AltStore Classic, open **My Apps → +**, choose the downloaded IPA in Files, and leave AltServer available on the PC to sign it.

Free sideloaded apps expire after seven days. Keep AltServer running on the same Wi-Fi for background refresh, or connect USB and tap **Refresh All** in AltStore before expiry. The free account is limited to three active sideloaded apps.

## Cost controls

Only manual dispatch can start the macOS job. It is limited to one 12-minute job at a time, cancels an older run if restarted, and stores the IPA as a one-day artifact. Avoid repeated dispatches. GitHub Free private-repository Actions include a monthly compute allowance, but macOS uses that allowance faster and excess usage can be billed. To enforce a hard account-level no-overage cap, set the GitHub Actions budget to **$0 with “Stop usage when budget limit is reached” enabled** in the account billing settings before running this workflow. The repository workflow cannot set that account billing switch itself.

This milestone does not validate installation on the physical iPhone. The current Windows checkout has no Git remote, so the workflow still needs to be pushed to the private GitHub repository and run there before an IPA can be delivered.
