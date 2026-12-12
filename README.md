# NeinGag

A minimal, ad-free 9GAG feed client for Android and iOS rebuilt as a Flutter app.

## Repository layout

```
app/           the Flutter client — see app/README.md for features, API notes and build instructions
design/        app icon sources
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
