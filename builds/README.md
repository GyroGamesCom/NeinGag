# Downloadable builds

Prebuilt binaries of NeinGag **1.1.0 (build 2)** for local installation — no
store account needed for Android, a sideloading tool for iOS.

> These artifacts are built from this repository's `app/` sources. Android is
> signed with the debug key (fine for sideloading, not for store upload) and the
> iOS `.ipa` is **unsigned** on purpose — see the iOS section.

## Files

| File | Platform | Size | Notes |
| --- | --- | --- | --- |
| [`android/NeinGag-1.1.0-universal.apk`](android/NeinGag-1.1.0-universal.apk) | Android | 37 MB | Works on all ARM phones/tablets — pick this if unsure |
| [`android/NeinGag-1.1.0-arm64-v8a.apk`](android/NeinGag-1.1.0-arm64-v8a.apk) | Android | 21 MB | 64-bit ARM (almost all phones since ~2017) |
| [`android/NeinGag-1.1.0-armeabi-v7a.apk`](android/NeinGag-1.1.0-armeabi-v7a.apk) | Android | 18 MB | Older 32-bit ARM devices |
| [`ios/NeinGag-1.1.0-unsigned.ipa`](ios/NeinGag-1.1.0-unsigned.ipa) | iOS | 8.9 MB | Unsigned — must be signed with your own Apple ID before installing |

Requirements: **Android 7.0+** (API 24) · **iOS 15.0+**.

Checksums are in [`SHA256SUMS.txt`](SHA256SUMS.txt):

```bash
cd builds
shasum -a 256 -c SHA256SUMS.txt
```

## Android — install in a couple of taps

1. Download the APK on the phone (or copy it over after downloading on a computer).
2. Open it from **Downloads** / your file manager.
3. If Android asks, allow **"Install unknown apps"** for the app you opened the
   file with (Files, Chrome, …).
4. Confirm the install. If Play Protect warns about an unknown developer, tap
   **More details → Install anyway**.
5. Launch **NeinGag**.

Updating later: install a newer APK over the old one — data is kept.

> The APK is signed with the debug keystore because the project has no release
> signing key yet. That is standard for self-hosted open-source builds; it only
> means the app cannot be uploaded to Google Play as-is.

## iOS — sideloading (Apple requires a signature)

iOS refuses to install unsigned apps, so the `.ipa` cannot simply be downloaded
and tapped. Sign it with your own Apple ID using one of these:

**Option A — Sideloadly (Windows or macOS, easiest)**

1. Install [Sideloadly](https://sideloadly.io/) and iTunes (Windows) / use the
   Mac build.
2. Connect the iPhone, drag `NeinGag-1.1.0-unsigned.ipa` into Sideloadly.
3. Enter your Apple ID, press **Start**, and enter the password / 2FA code.
4. On the phone: **Settings → General → VPN & Device Management → Trust** your
   Apple ID, then open the app.

**Option B — AltStore** — install [AltStore](https://altstore.io/), then
**My Apps → +** and select the `.ipa`.

**Option C — build and run from Xcode**

```bash
cd app
open ios/Runner.xcworkspace
```

Select the **Runner** target → **Signing & Capabilities** → choose your personal
team, change the bundle identifier if it clashes, pick your device and press
**Run**.

Notes:

- A free Apple ID signature expires after **7 days** (re-sign with the same tool;
  app data is preserved). A paid Developer Program account gives 1 year.
- Free accounts can have at most 3 sideloaded apps active at a time.
- The IPA has no embedded provisioning profile, so the tool/Xcode applies its own
  signature.

## Rebuilding from source

```bash
cd app
flutter pub get

# Android
flutter build apk --release --target-platform android-arm,android-arm64  # universal (ARM)
flutter build apk --release --split-per-abi                              # per-ABI, smaller

# iOS (unsigned .ipa)
flutter build ios --release --no-codesign
mkdir -p /tmp/Payload && cp -R build/ios/iphoneos/Runner.app /tmp/Payload/
(cd /tmp && zip -qry NeinGag-unsigned.ipa Payload)
```

Release history and future builds are published on the
[Releases](https://github.com/GyroGamesCom/NeinGag/releases) page as well.
