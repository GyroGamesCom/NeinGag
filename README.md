<p align="center">
  <img src="app/assets/app_icons/auto.png" width="160" alt="NeinGag icon">
</p>

# NeinGag

[![Builds](https://github.com/GyroGamesCom/NeinGag/actions/workflows/builds.yml/badge.svg)](https://github.com/GyroGamesCom/NeinGag/actions/workflows/builds.yml)
[![Pages](https://github.com/GyroGamesCom/NeinGag/actions/workflows/pages.yml/badge.svg)](https://gyrogamescom.github.io/NeinGag/)
[![Website](https://img.shields.io/badge/website-gyrogamescom.github.io%2FNeinGag-E5312B)](https://gyrogamescom.github.io/NeinGag/)
[![Latest release](https://img.shields.io/github/v/release/GyroGamesCom/NeinGag)](https://github.com/GyroGamesCom/NeinGag/releases)
[![License: MIT](https://img.shields.io/github/license/GyroGamesCom/NeinGag)](LICENSE)
[![Platforms](https://img.shields.io/badge/platform-Android%20%7C%20iOS-3DDC84)](builds/README.md)

Minimal, ad-free 9GAG feed client for Android and iOS, rebuilt as a Flutter app.

<p align="center">
  <a href="promo/neingag-9gag-promo.mp4"><img src="promo/neingag-promo.gif" width="360" alt="NeinGag promo animation"></a>
  <br>
  <sub>🎬 <a href="promo/neingag-9gag-promo.mp4">Watch the promo video with sound</a></sub>
</p>

## Highlights

- **Picks up exactly where you left off.** Every feed remembers its scroll position and caches its posts locally, so coming back to it — after switching tabs or restarting the app — lands you where you stopped with content already on screen: no spinner, no scrolling to find your place again. A cache older than 10 minutes is updated quietly in the background on open.
- **No surprise refreshes.** The feed never reloads under your finger and nothing refreshes on a timer while you read. Pull-to-refresh is optional, and double-tapping the active tab asks *“Do you want to refresh feed?”* before it clears your place and jumps to the top.
- **Seen once, gone everywhere.** Posts you scroll past are stored in an on-device seen cache once more than half the card is visible. A post seen in Home is filtered out of Top, Trending and Fresh too, and a refresh keeps paging until it finds posts you have not seen instead of showing the same list again. Voting works the same way on refresh: upvoted and downvoted cards stay in place while you read, then are skipped when the main feeds are refreshed and stay hidden across restarts (tag pages still show them).
- **Reposts, caught by the thumbnail.** Thumbnails of posts you have seen are fingerprinted on-device, and reposts with a matching image are skipped even when another user posted them. Repost memory defaults to 90 days and can be set from 30 days to a year, or turned off, in Settings → Feed.
- **Fast and battery-friendly.** No polling, no background workers, no analytics or ad SDKs. Android traffic runs through native OkHttp with connection reuse, lists build lazily, scroll saving is debounced, only one inline video plays at a time, off-screen players are paused and disposed, and caches stay bounded (80 MB / 300 images in memory, 250 images on disk).
- **Recents, without saving.** Every post you scroll past is kept in a local Recents list, so you can find it again even if you never upvoted or saved it.
- **Replies and sub-replies nest visibly.** Comment threads are drawn as one continuous tree at any depth, without sub-screens, so an answer stays indented under the reply it answers instead of collapsing into 9GAG's flat second level. Tap a comment to fold it with all of its replies; folding a long branch takes you back to where it started, and floating buttons collapse the thread or jump to the next comment. Replies that open with an `@name` are grouped under the comment they address, and the **Nest sub-replies** setting switches the extra depth off again.
- **Gestures that follow your finger.** A short swipe right anywhere in a post takes you back to the feed. Drag a photo or video down to dismiss it, double-tap to zoom a photo or pause a video, and pinch to zoom either.
- **Comments that keep up.** Comments and replies can carry a photo, GIF or video from the gallery or camera; GIFs animate inline, videos play in the fullscreen comment viewer, and any attachment can be downloaded from the `···` menu. Tapping a notification opens the notified post and scrolls straight to the comment — even a reply deeper in the thread.
- **Private by default.** Seen history, repost fingerprints, scroll positions, settings and saved posts stay on your device. Browsing works as a guest, with no telemetry and no consent popups.
- **A complete client, not just a viewer.** 9GAG, email, Google, Facebook and Apple sign-in; a side-menu account switcher that keeps several accounts signed in and swaps them without losing your feed position; post creation with photo, GIF or video; nested comments and replies with photo, GIF or video attachments; profiles; search and tag pages; saved posts; custom interests; notification inbox; block lists; push-notification settings.
- **Made to be tuned.** Light, dark or automatic theme, dim screen, auto-hiding floating tab bar, autoplay and a video sound toggle (muted by default), keep-playing controls, opt-in swipe-for-next-post that respects photo zoom, opt-in gesture haptics, “show seen posts”, hide reposts and their memory, pull-to-refresh, sub-reply nesting, a rearrangeable post action row and cache clearing.

## NeinGag vs. the official app

The official 9GAG app is a full social client; NeinGag deliberately focuses on
reading feeds without ads, tracking or background noise. A snapshot at the time
of writing:

| | NeinGag | Official 9GAG app |
| --- | --- | --- |
| Ads | None | Ads and sponsored posts |
| Analytics, consent & tracking SDKs | None | Present |
| Source code | Open source (MIT) | Closed source |
| Install | Sideload an APK or a self-signed IPA | Google Play / App Store |
| Seen posts | One local cache shared by Home, Top, Trending and Fresh | In-app setting, server-backed |
| Background activity | No polling, analytics or ad services | Push, ads and analytics services |
| Push notifications | Settings management only | Full delivery |

The comparison reflects the official Android/iOS app at the time of writing and
can change at any time.

## FAQ

**Is NeinGag really ad-free?**
Yes. No ads, sponsored posts, analytics SDKs, tracking pixels or consent
popups. Requests go to 9GAG's API and media hosts, plus the login provider you
choose for social sign-in.

**Do I need an account?**
No. Browsing, searching and reading comments work as a guest. Sign in only for
voting, posting, commenting, saving and your profile.

**Does it work offline?**
The last page of each feed, its scroll position and your seen history are
cached locally, so the app opens instantly and the cached feed stays readable
without a connection. Comments, search and fresh pages need the network.

**How does the app avoid showing the same post twice?**
Once more than half of a post card is visible, its ID goes into a local seen
cache, and its thumbnail is fingerprinted so matching reposts from other
users are hidden too. Home, Top, Trending and Fresh all filter against that
one cache, and posts you upvote or downvote are skipped when those feeds
refresh as well. Tag pages, search, profiles, Saved and Recents intentionally
still show seen and voted posts. Turn filtering off with Settings → Show seen posts, or
clear the history and repost memory in Settings → Feed.

**What data leaves my device?**
Only the requests needed to talk to 9GAG and, if you choose it, your social
login provider. There is no telemetry, crash reporting or advertising ID
access. Seen history, repost fingerprints, scroll positions, settings and local
saves never leave the phone.

**Why does it open instantly?**
Each feed's posts and scroll position are stored in a local SQLite cache and
rendered before any network call. A cache older than 10 minutes is refreshed
quietly in the background; the feed itself never refreshes on a timer.

**Does it drain the battery?**
There is no polling, no background refresh and no ad or analytics SDK. Only one
inline video plays at a time, off-screen players are paused and disposed, and
image caches are bounded. Battery use is essentially network plus playback.

## Screenshots

A clean, modern look with matching light and dark themes: white cards on a
soft grey canvas, a frosted floating tab bar that follows the theme, clear
vote states, and an inset, grouped settings screen. Tap the cat logo to open
the menu.

| Feed | Comment threads | Settings |
| :---: | :---: | :---: |
| <img src="screenshots/feed.png" width="260" alt="Feed, light theme"> | <img src="screenshots/comments.png" width="260" alt="Threaded comments"> | <img src="screenshots/settings.png" width="260" alt="Settings, light theme"> |

| Dark feed | Menu | Dark settings |
| :---: | :---: | :---: |
| <img src="screenshots/feed-dark.png" width="260" alt="Feed, dark theme"> | <img src="screenshots/drawer.png" width="260" alt="Side menu"> | <img src="screenshots/settings-dark.png" width="260" alt="Settings, dark theme"> |

## Download & install

Prebuilt binaries live in [`builds/`](builds/) — see
[`builds/README.md`](builds/README.md) for full, step-by-step instructions.

| Platform | Download | Requirements |
| --- | --- | --- |
| Android | [`NeinGag-1.5.0-universal.apk`](https://github.com/GyroGamesCom/NeinGag/releases/download/v1.5.0/NeinGag-1.5.0-universal.apk) (38 MB, all ARM devices) · [arm64-v8a](https://github.com/GyroGamesCom/NeinGag/releases/download/v1.5.0/NeinGag-1.5.0-arm64-v8a.apk) (21 MB) · [armeabi-v7a](https://github.com/GyroGamesCom/NeinGag/releases/download/v1.5.0/NeinGag-1.5.0-armeabi-v7a.apk) (19 MB) | Android 7.0+ |
| iOS | [`NeinGag-1.5.0-unsigned.ipa`](https://github.com/GyroGamesCom/NeinGag/releases/download/v1.5.0/NeinGag-1.5.0-unsigned.ipa) — sign with Sideloadly/AltStore/Xcode | iOS 15.0+ |

**Android:** open the APK, allow "Install unknown apps" when asked, confirm.
**iOS:** Apple does not allow unsigned apps, so the `.ipa` must be signed with
your own Apple ID (Sideloadly, AltStore, or Xcode) — a free Apple ID signature
lasts 7 days.

Verify downloads with [`SHA256SUMS.txt`](https://github.com/GyroGamesCom/NeinGag/releases/download/v1.5.0/SHA256SUMS.txt).
All downloads are hosted on the [Releases](https://github.com/GyroGamesCom/NeinGag/releases) page.

## Repository layout

```
app/           the Flutter client — see app/README.md for features, API notes and build instructions
builds/        downloadable Android APKs and the unsigned iOS IPA
design/        app icon sources
screenshots/   README screenshots
website/       static project site deployed to GitHub Pages
CHANGELOG.md   release history
```

## Quick start

```bash
cd app
flutter pub get
flutter build apk --debug
adb install -r build/app/outputs/flutter-apk/app-debug.apk
```

## Releasing

Raise `version` in `app/pubspec.yaml`, give that version its own section in
`CHANGELOG.md` and push to `master`. The [`Builds`](.github/workflows/builds.yml)
workflow then builds the APKs and the unsigned IPA and publishes them as a GitHub
release with the changelog section as its notes. Pushes that keep the version
release nothing; run the workflow by hand to get test builds without a release.

The APKs are signed with the keystore in the `ANDROID_KEYSTORE_BASE64` repository
secret. It must stay the same, or installed apps cannot be updated.

## Changelog

Release notes are in [CHANGELOG.md](CHANGELOG.md).

## License

MIT — see [LICENSE](LICENSE).

> This is an unofficial client for personal/educational use. The API may change at any time; respect 9GAG's terms and content rights.
