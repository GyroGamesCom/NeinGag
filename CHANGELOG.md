# Changelog

All notable changes to NeinGag are documented here. This project follows
[Semantic Versioning](https://semver.org/) and the format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Changed

- **Swipe for next post** takes the feed along: going back from a post you
  swiped to lands on that post in the feed instead of the one you opened first,
  and a video you swiped to plays on there. Posts you swiped through count as
  seen, just like posts you scrolled past.

## [1.5.0] - 2026-12-25

### Added

- Top-bar images and GIFs only toggle: switch feeds between everything and
  only still images/GIFs immediately. 9GAG delivers silent GIFs and videos
  alike as `Animated` MP4s, so audio-bearing clips (`hasAudio: 1`), regular
  videos, text and poll posts are hidden; playback stays muted and shown posts
  are not recorded in the seen history. The preference persists and is also in
  Settings → Feed.
- A short swipe right anywhere in a post goes back to the feed: the split view
  and the comments slide off by themselves, a fullscreen photo flies back to its
  feed card and a video glides off. A fullscreen photo or video can also be
  dragged down to dismiss it, which can be taken back before letting go. The
  media, split and comments stages move with the drag as well, and dragging up
  from fullscreen media opens the comments full screen. Pictures and videos
  attached to comments close the same way.
- Pushing a new version to `master` builds the Android and iOS apps on GitHub
  Actions and publishes them as a release with its changelog notes.
- “Gesture haptics” in Settings → Media: tactile feedback for the viewer's
  swipes and drags, off by default.
- Floating thread controls: while the start of a long thread is scrolled away,
  buttons collapse the thread or jump to the next (hold: previous) comment.
  “Collapse all” / “Expand all” sits at the top of the comments.
- A reply can be cancelled in the comment composer, holding a comment opens its
  actions, and the actions include “View profile”.
- Holding a picture in the feed opens the post menu, and tapping a post's title
  opens the post.

### Changed

- Comment threads are one continuous tree at any depth with capped indentation;
  the “Continue this thread” sub-screens are gone. Tapping a comment folds it
  with all of its replies into one row, tapping a guide line folds the comment
  it belongs to, and folding a branch whose start is scrolled away lands on it.
- Photos and videos zoom in place: they open fully visible instead of at 1.3×
  and pinching always works. Double-tap zooms a photo into the tapped spot and
  back out, and pauses or resumes a video or GIF. “Double-tap for fullscreen” in
  Settings is now “Double-tap to zoom”.
- Tapping fullscreen media shows or hides the title, the back button and a
  video's controls together, and the video uses the whole screen behind them.
  “Fullscreen overlay” in Settings decides whether they start out visible.
- Pictures, videos and GIFs from comments work the same in full screen: they
  open without the close button and controls, a tap brings them up, and GIFs can
  be paused and scrubbed like videos when 9GAG offers a video version.
- A single tap in the feed opens the post immediately. Double-tap in the feed is
  gone; videos play and pause with their buttons.
- Feed cards reserve the height of their media up front and pictures load ahead
  of the screen, so the feed no longer jumps while scrolling. Further comments
  load automatically near the end of the list.
- Feed videos start, and posts count as seen, only after staying in view for a
  moment, so a fling no longer triggers either for everything it passes.
- Blocking a user from a post asks for confirmation.
- **Swipe for next post** completes after about a third of the screen or with a
  quick flick, without waiting for the finger to lift, and no longer stops at
  the posts that were loaded when the viewer was opened. In the split view it
  also works over the comments.

### Fixed

- Restoring a deep scroll position no longer stops short of where the feed was
  left.
- A failed vote in saved, search and profile lists is taken back.
- Messages in the feed replace each other instead of queueing up.

## [1.4.0] - 2026-12-16

### Added

- Poll support: poll posts are detected from their `polling` payload even
  though 9GAG keeps `type` as `Photo`, render tappable options in the feed and
  post viewer, vote through `POST /v2/poll/vote` with optimistic updates,
  refresh active results through `GET /v2/poll/results`, and show percentages,
  result bars, vote counts, remaining time or poll duration. Hide polls is on
  by default in Settings → Feed and removes polls from feeds, search and
  profile lists (re-enable it to see polls again).
- Project website in `website/`, deployed to GitHub Pages at
  <https://gyrogamescom.github.io/NeinGag/> by the `Pages` workflow. It presents
  features, screenshots, a comparison with the official app, download links for
  the latest release, installation steps and FAQ.
- Website SEO metadata: canonical URL, robots/Open Graph/Twitter tags, JSON-LD
  structured data, `robots.txt` and `sitemap.xml`.
- The Pages workflow builds a minified site (`website/dist/`) with `npm run
  build`, minifying HTML, CSS, JavaScript and the web manifest on every deploy.

### Fixed

- Animated comment media delivered as MP4 now plays as a video instead of
  being loaded as an image, with a play badge on its thumbnail.

## [1.3.0] - 2026-12-15

### Added

- Animated post viewer transitions: opening a photo flies it from the feed card
  into the viewer, comments open as a rising sheet, and other detail pages use a
  gentle fade and scale instead of an instant screen swap.
- Focused comment threads: "Continue this thread" opens the deeper replies as a
  focused thread with back navigation and a right-swipe return, remembering
  your place in the parent thread.
- Tapping the vertical rail of a comment thread collapses it, and reply
  branches curve into the rail.

### Changed

- Upvoted and downvoted posts stay on screen until the main feed is refreshed
  instead of disappearing immediately. They are still skipped on refresh and
  remembered locally across restarts.

### Fixed

- Swiping up on the Comments bar with the comment count and hashtags now
  expands the comments to fill the screen, just like swiping up on the media.
- The bell badge no longer keeps showing a notification that was already
  deleted from the inbox. Opening notifications clears it immediately, and
  refreshes verify that an unread notification still exists before showing a
  count.
- Refreshing the feed from the top no longer flashes the old seen list, and
  posts seen or voted on while a refresh or load-more request was in flight are
  filtered out instead of reappearing. Seen tracking also keeps unique keys for
  feed cards so the same post in several tabs no longer interferes with it.
- Infinite scroll no longer gets stuck on the bottom loader after thumbnails
  are fingerprinted: thumbnail fingerprints no longer deadlock, repost checks
  time out and fail open, and iOS feed requests also time out while reading
  the response body.

## [1.2.0] - 2026-12-14

### Added

- Repost detection compares perceptual hashes of seen post thumbnails on-device
  and skips reposts with a matching image, even from another user. Repost
  memory defaults to 90 days, can be set from 30 days to a year, or turned off
  in Settings → Feed.
- Video sound toggle, muted by default. Sound can be switched on or off from
  the top bar or Settings → Media.
- Delete actions for posts, comments and replies, plus comment editing by
  deleting and reposting the updated text while keeping any leading `@name`
  mention.
- Upvoted and downvoted posts are hidden from the main feeds (Home, Top,
  Trending and Fresh). Voting removes the card immediately, the choice is
  remembered locally across restarts, and tag pages still show voted posts.
- Account switcher in the side menu: sign in with several 9GAG accounts, add
  another account without signing out first, and switch between them (or back
  to guest) from one sheet. Each saved account keeps its own token, profile and
  content preferences, and switching leaves the feed lists and their scroll
  positions untouched.
- Download comment and reply attachments from the `···` menu: photos, GIFs
  and video comments are saved to the NeinGag gallery album like post media.
  Animated comments keep their original GIF file.
- Custom interests in the Interests panel: add your own tag (for example
  `GTA6`), pin it, and remove it again. Custom entries persist locally and load
  posts from the matching 9GAG tag.
- Comment and reply attachments: pick a photo, GIF or video from the gallery
  (or take one with the camera) and send it with the comment.
- Video comment playback in the fullscreen comment media viewer.
- Notification inbox with the original app's All/Mentions tabs, unread rows,
  read-all, the 9GAG avatar and post previews, and the bell badge on the top
  bar driven by the account's unread count.
- Notification taps open the notified comment inside NeinGag and scroll to it,
  including replies that are not on the first comment page.
- Simulated sub-reply nesting: replies that start with an `@name` are grouped
  under the comment they answer, with their own expand/collapse controls. The
  **Nest sub-replies** setting is on by default and only changes how the thread
  is drawn; posting keeps 9GAG's two-level rules.
- The app version (for example `Version 1.1.0 (2)`) is shown at the bottom of
  the side menu, below **Log out**.

### Changed

- **Swipe for next post** is now off by default. It can still be enabled in
  Settings → Media.
- The Interests panel now matches the redesigned side menu: cat-logo header,
  uppercase section labels, icon-badge rows and a highlighted active interest,
  with **Add interest** pinned above the bottom edge.
- Opening Interests from the side menu now shows the interests panel right
  away instead of landing on the first interest.

### Fixed

- GIF comments animate inline again, and a second media pick is blocked while
  the first is still loading.
- Media pickers wait for the action sheet to dismiss before opening.
- The media viewer's back arrow matches the rest of the app.
- Long post titles in the fullscreen media viewer and overlay now wrap onto
  multiple lines instead of being cut off with an ellipsis.
- Double-tapping a fullscreen photo now zooms in further (1.3× to 2.6×)
  instead of zooming out and closing the viewer; double-tap again to return to
  the resting zoom.
- Swiping down or right closes the fullscreen media viewer once the photo is
  zoomed back out, and zooming out by pinch also restores swipe-for-next-post
  instead of leaving the viewer stuck in its zoomed gesture state.
- Double-tapping an already fullscreen picture now opens directly at the 2.6×
  zoom, and the resting 1.3× fullscreen photo can be panned instead of being
  locked in place.
- Swiping left in the fullscreen viewer no longer skips to the next post while
  a photo is zoomed in; the drag pans the picture instead.
- Swipe for next post keeps working for every post in a row instead of only
  the first one, and short quick flicks (down to about 56 dp) are recognised
  instead of being ignored.
- The Interests screen now uses the cat logo as its menu button instead of the
  default hamburger icon, matching the rest of the app.
- Replying to a subcomment now stays in the same two-level thread as the
  original app: the reply is added next to the other subcomments with an
  `@name` mention instead of failing on an extra nesting level.
- Editing a reply now keeps the leading `@name` it answers instead of
  re-prefixing the author's own handle.

## [1.1.0] - 2026-12-12

A redesign for a cleaner, more modern look.

### Changed

- New visual system with matching light and dark themes: neutral white cards
  with a hairline edge on a soft grey canvas (no more tinted cards in light
  mode), rounder corners and calmer typography.
- The cat logo in the top bar now opens the menu; the separate menu button is
  gone. The top bar is frosted glass.
- Redesigned side menu: account card, prominent Create post button, Library
  section, and Settings pinned to the bottom.
- Settings rebuilt as inset, grouped cards with coloured icons, short labels,
  counts for block lists and sliding segmented controls for theme and dim
  screen.
- The floating tab bar follows the theme: frosted white in light mode,
  graphite in dark mode, with a red highlight for the selected tab.
- Comment reply rails now hang from the parent comment's avatar.

### Fixed

- Upvotes and downvotes are now obvious in the feed and in comments: an
  active vote fills its pill with colour (red up, indigo down), with a short
  bounce and haptic tap.
- Post buttons that are wider than in the arrange preview no longer get cut
  off at the right edge of the card.

## [1.0.0] - 2026-12-12

First public release.

### Added

- Home, Top, Trending and Fresh feeds with infinite scroll, optional
  pull-to-refresh and a confirmation sheet before a double-tap refresh.
- Per-feed scroll memory and a local SQLite feed cache for instant starts,
  including from an old or slow connection; caches older than 10 minutes
  refresh silently in the background.
- Shared local seen cache: a post seen in one main feed is hidden in the
  others, and refresh pages past seen posts until it finds unseen ones.
- Recents: a local history of posts you scrolled past, without saving them.
- Floating, auto-hiding tab bar with haptic feedback.
- Full auth: 9GAG/email/password, Google, Facebook, Apple, guest browsing,
  password reset/change, email verification, account deletion and token
  renewal.
- Post composer with photo, GIF and video uploads, tags, anonymous/sensitive
  flags and upload-quota checks.
- Post interactions: votes, comments, save (local and server), copy link,
  download media, block user and open in browser.
- Media viewer with swipe stages, seamless feed-to-fullscreen video handoff,
  inline autoplay, gestures and a seek bar.
- Nested comments with reply trees, pagination, votes, attachments,
  follow-thread, report and block actions.
- Profiles, post search, tag pages, blocked tags/titles/interests/users,
  safe browsing and offensive-comment filtering.
- Push-notification settings and local reminder toggles with a master switch.
- Appearance and behaviour settings: theme, dim screen, media controls,
  gestures, pull-to-refresh, show seen posts, rearrangeable action buttons and
  cache clearing.
- Bounded media caches: 80 MB / 300 images in memory, 250 images / 7 days on
  disk; one inline video at a time with off-screen disposal.
- Android APKs (universal, arm64-v8a, armeabi-v7a) and an unsigned iOS IPA.

### Known limitations

- The 9GAG API is unofficial and may change without notice.
- Posting, commenting, voting and server-side saves require an account.
- Profile Comments scans recent commented posts because 9GAG exposes no
  direct comment-history endpoint.
- Some HLS/YouTube video sources may not play.
- Push notifications are settings parity; the app does not register for
  remote push delivery.

[1.5.0]: https://github.com/GyroGamesCom/NeinGag/releases/tag/v1.5.0
[1.4.0]: https://github.com/GyroGamesCom/NeinGag/releases/tag/v1.4.0
[1.3.0]: https://github.com/GyroGamesCom/NeinGag/releases/tag/v1.3.0
[1.2.0]: https://github.com/GyroGamesCom/NeinGag/releases/tag/v1.2.0
[1.1.0]: https://github.com/GyroGamesCom/NeinGag/releases/tag/v1.1.0
[1.0.0]: https://github.com/GyroGamesCom/NeinGag/releases/tag/v1.0.0
