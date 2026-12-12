# NeinGag

Minimal, ad-free 9GAG feed client for Android and iOS, rebuilt as a Flutter app.

## Screenshots

| Feed | Video & comments | Settings |
| :---: | :---: | :---: |
| <img src="screenshots/feed.png" width="260" alt="Feed"> | <img src="screenshots/comments.png" width="260" alt="Video and comments"> | <img src="screenshots/settings.png" width="260" alt="Settings"> |

## Download & install

Prebuilt binaries live in [`builds/`](builds/) — see
[`builds/README.md`](builds/README.md) for full, step-by-step instructions.

| Platform | Download | Requirements |
| --- | --- | --- |
| Android | [`NeinGag-1.0.0-universal.apk`](https://github.com/GyroGamesCom/NeinGag/releases/download/v1.0.0/NeinGag-1.0.0-universal.apk) (37 MB, all ARM devices) · [arm64-v8a](https://github.com/GyroGamesCom/NeinGag/releases/download/v1.0.0/NeinGag-1.0.0-arm64-v8a.apk) (20 MB) · [armeabi-v7a](https://github.com/GyroGamesCom/NeinGag/releases/download/v1.0.0/NeinGag-1.0.0-armeabi-v7a.apk) (18 MB) | Android 7.0+ |
| iOS | [`NeinGag-1.0.0-unsigned.ipa`](https://github.com/GyroGamesCom/NeinGag/releases/download/v1.0.0/NeinGag-1.0.0-unsigned.ipa) — sign with Sideloadly/AltStore/Xcode | iOS 15.0+ |

**Android:** open the APK, allow "Install unknown apps" when asked, confirm.
**iOS:** Apple does not allow unsigned apps, so the `.ipa` must be signed with
your own Apple ID (Sideloadly, AltStore, or Xcode) — a free Apple ID signature
lasts 7 days.

Verify downloads with [`SHA256SUMS.txt`](https://github.com/GyroGamesCom/NeinGag/releases/download/v1.0.0/SHA256SUMS.txt).
All downloads are hosted on the [Releases](https://github.com/GyroGamesCom/NeinGag/releases) page.

## Repository layout

```
app/           the Flutter client — see app/README.md for features, API notes and build instructions
builds/        downloadable Android APKs and the unsigned iOS IPA
design/        app icon sources
screenshots/   README screenshots
```

## Quick start

```bash
cd app
flutter pub get
flutter build apk --debug
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

## License

MIT — see [LICENSE](LICENSE).

> This is an unofficial client for personal/educational use. The API may change at any time; respect 9GAG's terms and content rights.
