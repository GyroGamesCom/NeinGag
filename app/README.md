# NeinGag

A minimal Flutter feed client — NeinGag. No ads, no consent SDKs, no analytics.

## Features

- **Feed tabs** — Home, Top, Trending, Fresh, with optional pull-to-refresh, double-tap a tab to refresh that feed (confirmed by a bottom sheet) and jump straight back to the very top, and infinite scroll.
- **Images & GIFs only toggle** — the image icon in the top bar switches feeds between everything and only still images and silent GIFs immediately. Posts whose animated media has an audio track (`hasAudio: 1`), regular videos, text and polls are hidden; playback stays muted and shown posts are not marked as seen. More pages load automatically when the filtered feed runs out. The choice is remembered and also available as Settings → Feed → Images & GIFs only.
- **Floating tab bar** — an iOS-style dark translucent pill that blurs the feed scrolling beneath it, with rounded corners, a highlighted active tab and haptic feedback on tap. It slides away while you scroll down and comes back after the feed moves up about 30% of the screen (or reaches the top of the feed); the floating top bar hides and returns together with it without moving the feed. This can be turned off in Settings.
- **Auth** — every login method from the original app: 9GAG username/email + password, email sign-up, Google, Facebook, Apple and guest browsing, plus forgot password, change password, set a password on social accounts, resend email verification, account deletion and automatic token renewal. The classic 9GAG login sends MD5(password) exactly like the original client; email sign-up sends the same `SHA1(email + fullName + password + "9GAG-EMAIL-SIGNUP")` hash.
- **Account switcher** — the side menu keeps several signed-in accounts. Add a second account without signing out first, switch between them (or continue as a guest) from one sheet, and remove accounts you no longer need. Every account keeps its own token and cached profile, and switching swaps the session in place, so the feeds stay on the same posts and scroll positions instead of jumping back to the top.
- **Create post** — the left menu has a full post composer: pick a photo, GIF or video from the gallery or camera, write a title (6–120 characters), add up to three tags, mark the post anonymous or sensitive, and publish through the same `post-submit` pipeline as the official app (`imageData` → `metaData` → `triggerCreation`), with upload-quota checks and live progress.
- **Post interactions** — up/down vote, comment count, save, copy link, download media, block user, open in browser.
- **Polls** — 9GAG polls are recognised from their `polling` metadata even when the post type is `Photo`. Options can be tapped to vote (login required), with the result optimistically shown and then refreshed from `POST /v2/poll/vote`. While a poll is active and unvoted no results are revealed; after voting or when the poll ends, percentage bars appear with the chosen option or winner highlighted, alongside the vote count and “Ends in …” / “Ended in …” status. Active polls refresh their counts from `GET /v2/poll/results`. **Hide polls** is on by default in Settings → Feed and filters polls from feeds, search and profile lists.
- **Media viewer** — tap a feed photo, video or post title to open it at once; there is no double-tap to wait for. A photo expands from the feed card into the viewer with a shared-element transition, and comments open as a rising sheet. The viewer sits on top of the still-mounted feed and a playing video hands its live player over to it, so it continues frame-for-frame without pausing, reloading or showing a loader. A short swipe right anywhere is enough to go back: the split view and the comments slide off to the feed by themselves, a fullscreen picture flies back to its feed card, and a fullscreen video glides off and fades. Gestures follow the finger and can be taken back before they complete: drag a fullscreen photo or video down to dismiss it, and drag the media or the Comments bar up and down to move through the three stages (fullscreen media, split media/comments, comments-only). Dragging up from fullscreen media goes straight to the comments; the split view is a stop on the way back down. Pulling the comment list down from its top moves the stages as well. A swipe left on the media, or on the comments in the split view, opens the next post from the same feed and loads more as it goes (off by default; turn it on in Settings). The feed underneath keeps up, so going back lands on the post you swiped to. Tap fullscreen media to show or hide the title, the back button and a video's controls; they start hidden unless **Fullscreen overlay** is on in Settings; long titles wrap onto multiple lines so the whole title stays readable. The video keeps playing while you read comments in the split view; in the comments-only stage it pauses and resumes where it left off when the media becomes visible again, with elapsed time, duration and a draggable seek bar in the controls.
- **Inline feed video** — videos autoplay once they have stayed in view for a moment, so a fling does not start every video on its way. Autoplay needs one manual play per app session when enabled; turning the setting off makes every video start only on tap. The play button plays in the feed, the control bar pauses, and a tap anywhere else on the picture opens the viewer. Only one inline video plays at a time.
- **Zoom** — photos and videos open with the whole picture visible. On a picture, double-tap zooms into the spot you tapped and double-tap again zooms back out; on a video or GIF, also one from a comment, it pauses and resumes. Pinching zooms both at any time. Long comic strips zoom until they fill the width of the screen. While zoomed in, dragging pans the picture and the swipe gestures are parked. Double-tap to zoom can be turned off in Settings, which also makes single taps on pictures react without a delay. Pictures attached to comments zoom the same way, and comment pictures and videos close with a drag up, down or to the right.
- **Feed cards** — cards reserve the exact height of their picture before it has loaded, so the feed never shifts while you scroll, and pictures are fetched a little ahead of the screen. Holding a picture opens the post menu under your finger.
- **Comments** — every loaded reply is drawn in one continuous tree with compact, capped indentation, however deep it goes; there are no sub-screens to swipe back from. Tap a comment to fold it and all of its replies into a single row with a preview and a “+N” count, and tap the row to open it again. Tapping a guide line folds the comment that line belongs to. Folding a comment whose start is scrolled away lands on its row, so you never lose your place. While you are inside a long thread, floating buttons collapse the thread or jump to the next comment (hold for the previous one), and **Collapse all** / **Expand all** sit at the top of the list. Replies load per thread with “View N replies”, and further comments load as you approach the end of the list. Up/down votes (tap the active vote again to clear it; the choice is cached locally), clickable links, and reply posting (login required), guest read access. Replies whose text starts with an `@name` are grouped under the comment they answer to simulate deeper nesting (on by default; **Nest sub-replies** in Settings → Comments & notifications), while 9GAG still stores every thread two levels deep. The composer can attach a photo, GIF or video from the gallery or camera (login required); images are shown inline, GIFs animate inline, and videos play in the fullscreen comment viewer. Holding a comment or tapping its `···` button opens a menu with view profile, share, copy comment link, copy comment text, download media (the attached image, GIF or video, saved to the gallery like post media), follow/unfollow thread, report comment and block user.
- **Profiles** — your own avatar, full name, emoji status, join age and about, with Posts / Upvotes / Comments / Saved tabs (login required). Tapping any avatar or name in the feed or comments opens that 9GAGGER's public profile with their avatar, details, Posts and Upvotes. The Comments tab scans the posts where that user commented, lists their actual comment texts (including media comments) and opens the post when a comment is tapped.
- **Search** — post search with tag chips.
- **Tag pages & blocked tags** — tap any tag chip in a feed to open a feed with only that tag, paginated from the tag-search endpoint. The tag page’s three-dot menu blocks or unblocks the tag; blocked tags are hidden from feeds and search and can be managed in Settings → Contents you see → Blocked tags (synced to the 9GAG block-tag list when logged in).
- **Contents you see** — Settings has the original app’s block-list section: blocked titles (words/phrases), blocked interests, blocked tags and blocked users. Titles/tags/users load from 9GAG’s block lists and can be unblocked there; blocked titles and tags also filter posts locally and are kept up to date while a feed is open. Interests are stored locally, matching the original client.
- **Drawer** — Create post, Home, Recents, Interests, Saved, the account switcher, Settings, Login.
- **Interests** — tapping Interests opens the left-side interest panel straight away, styled like the redesigned side menu (cat-logo header, icon badges, uppercase sections and a highlighted active interest) with Home at the top, pinned interests and long-press/pin controls. Add your own interests (for example `GTA6`) from the panel; custom interests behave like the built-in ones, load posts from the matching 9GAG tag, can be pinned and can be removed again.
- **Settings** — light/dark/automatic theme, dim screen (Off / On / Auto; Auto follows dark mode, with a quick toggle in the top bar while dark mode is on), autoplay videos, keep video playing while reading comments, double-tap to zoom, fullscreen overlay toggle (off by default), swipe-left-for-next-post toggle (off by default), gesture haptics toggle (off by default), follow-thread-on-reply toggle (on by default, like 9GAG), nest-sub-replies toggle (on by default), pull-to-refresh toggle, hide polls toggle (on by default), hide reposts, horizontal drag-to-arrange post buttons (snap, never overlap), push notifications (the original app’s per-type 9GAG categories plus local reminders, with a **Turn off all** master switch), show-seen, Contents you see block-list manager (titles, interests, tags, users), image-cache clearing, account.
- **Push notifications** — the original app’s notification settings page: per-type categories from `GET /v2/user-push-settings/locale/en_US` (comments, upvotes, mentions and the other account types) are toggled through `POST /v2/user-push-settings-update`, alongside the local upload/suggested-section/new-post/streak/featured-post reminders. **Turn off all** switches every local and account notification off at once, locks the individual switches while it is on, and restores the previous mix when turned back off.
- **Notifications inbox** — the bell in the top bar shows the account’s unread count from 9GAG’s notification service. The inbox mirrors the original app with **All** and **Mentions** tabs, grouped activity (“X and Y upvoted your comment”), unread highlighting, post thumbnails, pagination and **Read all**. Tapping a comment notification opens the post inside NeinGag with the comments visible and scrolls to the exact comment, loading its reply thread when needed instead of opening the 9GAG website.
- **Seen cache** — posts you look at (more than half the card, or of the screen for tall posts, visible for a moment) are stored locally and hidden on the next refresh. The cache is shared by Home, Top, Trending and Fresh, so a post seen in one section is not repeated in another; a refresh auto-loads further pages until it finds unseen posts. Upvoted and downvoted posts also stay on screen until the feed is refreshed, then are skipped and remembered locally across restarts. Tag pages, search, profiles, saved and recents intentionally still show seen and voted posts.
- **Bounded media cache** — 80 MB / 300-image memory cap, 250-image / 7-day disk cache; inline video controllers are paused off-screen and disposed with their feed card. Settings has a “Clear image cache” action.
- **Scroll memory & instant start** — each feed's scroll offset and posts are persisted, so a relaunch restores the exact position with content already rendered instead of a spinner; caches older than 10 minutes refresh silently in the background. Feed refresh never happens on a timer, and double-tapping the active tab asks before refreshing and jumping to the top.

## API notes

All requests are signed:

```
9GAG-REQUEST-SIGNATURE = SHA1("*<timestamp>_._<appId>._.<installationId>9GAG")
```

Headers: `9GAG-TIMESTAMP` (ms), `9GAG-APP_ID`, `9GAG-DEVICE_UUID`, `9GAG-REQUEST-SIGNATURE`, `9GAG-API_VERSION: 1`, `X-Package-ID`, `X-Package-Version`, `X-Device-UUID`, `9GAG-DEVICE_TYPE: android`, `9GAG-CONSENT_ANALYTICS: 0`, `Accept: application/json`.

Key endpoints used:

- `GET /v2/guest-token`
- `POST /v2/user-token/loginMethod/9gag/loginName` (`loginName`, MD5 `password`, `language`)
- `POST /v2/user-token/loginMethod/email` (`email`, `fullName`, `password`, `hash`, `ageVerified`, `language`)
- `POST /v2/user-token/loginMethod/google|facebook|apple` (`userAccessToken`, `language`)
- `POST /v2/user-token/loginMethod/renew`
- `POST /v2/user-forgot-password`, `/v2/user-change-password`, `/v2/user-password`
- `POST /v2/account/resend-verification`, `/v2/user-delete-account`
- `GET /v2/feed-list`, `GET /v2/post-list`, `GET /v2/search`, `GET /v2/tag-search`
- Feed tabs: Home/Top/Trending/Fresh use `post-list?type=hot|top|trending|fresh` and paginate with `olderThan=<last post id>`. `feed-list` only honours `type=fresh`; every other `type` (and no type) returns the same home feed, which is why it cannot power distinct ranked tabs.
- `GET /v2/user-profile?accountId=...|loginName=...` for public profiles
- `POST /v2/vote`, `POST/DELETE /v2/post-save`, `POST /v2/user-block/accountId/{id}`
- Block lists: `GET /v2/user-block`, `DELETE /v2/user-block/accountId?accountId=...`, `GET/POST/DELETE /v2/user-mute-list` (blocked titles), `GET/POST/DELETE /v2/block-tag` (blocked tags)
- Push settings: `GET /v2/user-push-settings/locale/en_US` (category labels + 0/1 values), `POST /v2/user-push-settings-update` (complete `{typeKey: 0|1}` form map)
- `GET /v2/post-quota`, `POST /v2/post-submit` (`imageData` multipart, then `metaData`/`triggerCreation` form steps)
- `GET/POST /v2/follow-thread` (`threadId`, `follow=0|1`)
- `POST https://comment.9gag.com/v2/comment-list.json`, `/v1/comment.json`, `/v1/like.json` (`value=-1|0|1`), `/v1/report.json` (`userReportData`), `/v1/media.json` (multipart `blob`)

The device installation ID is generated once (`v6-<epoch-ms>-<uuid>`) and stored in SharedPreferences. Guest tokens are fetched on first launch. A `401` retries once after `loginMethod/renew`; expired sessions renew on startup and fall back to a guest token if renewal fails.

### Social sign-in

Google, Facebook and Apple open the provider's OAuth page in an in-app browser (`webview_flutter`) and exchange the returned access token with 9GAG's login endpoint. The defaults are the public client ids used by 9GAG's own web/mobile clients:

```bash
flutter run \
  --dart-define=MYGAG_GOOGLE_CLIENT_ID=... \
  --dart-define=MYGAG_GOOGLE_REDIRECT_URI=... \
  --dart-define=MYGAG_FACEBOOK_APP_ID=... \
  --dart-define=MYGAG_APPLE_CLIENT_ID=... \
  --dart-define=MYGAG_APPLE_REDIRECT_URI=...
```

These providers can change or block third-party clients at any time. Social sign-in uses the platform WebView and is available on Android, iOS and macOS; on other targets the social buttons explain this, while 9GAG, email and guest login still work.

## Architecture

```
lib/
  core/
    api/             ApiBase (signing, session, transport) + one domain mixin per
                     file: auth, feeds, comments, posts, users, push; ApiException
    accounts.dart     saved multi-account sessions + the account switcher store
    post_uploader.dart   post-submit upload pipeline
    social_auth.dart     OAuth URLs/token parsing
    db.dart              LocalDb interface + SqliteDb (sqflite)
    settings.dart, image_cache.dart, links.dart, action_layout.dart, log.dart
  models/       user, post, comment, auth_session + api_models, cached_feed
                (models.dart re-exports the domain models)
  state/        AppState, FeedController, UserCommentsController, BlockLists
  ui/           shell, feed, post card, detail viewer, media player, viewer/ (gestures, zoom),
                comments/, login/, create_post/, profile, search, notifications,
                settings, recents, saved, interests
android/
  .../ApiBridge.kt   native OkHttp transport (platform channel `neingag/api`)
```

Dart's `dart:io` client is rejected by 9GAG's edge with `401 Not authorized` even with correct headers, so Android requests are routed through a small `MethodChannel` to **OkHttp** — the same HTTP stack the official app uses. Non-Android platforms fall back to `IOClient`.

## Build

```bash
cd app
flutter pub get
flutter build apk --debug
# or
flutter run -d <device>
```

The debug APK is at `build/app/outputs/flutter-apk/app-debug.apk`.

## Limitations

- Creating posts, posting comments, voting, saving to server and profile tabs require a logged-in account.
- The composer uploads photos, GIFs and videos without transcoding: images/GIFs are capped at 10/20 MB and videos at 20 MB and 10 minutes, matching the official client's limits. Longer or larger videos need to be trimmed first.
- 9GAG does not expose a direct user-comment history endpoint, so the profile Comments tab scans recent commented posts (top-level comments plus a bounded number of reply threads). Very old or deeply nested comments may be missed.
- Videos/GIFs play via `video_player` (MP4); some 9GAG HLS/YouTube sources may not play.
- The notification service can lag behind a push delivery; pull-to-refresh in the inbox reloads the list.
- The API is unofficial and can change without notice. Use responsibly and respect 9GAG's terms.
