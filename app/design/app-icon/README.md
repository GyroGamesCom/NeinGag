# NeinGag app icon ("Nope cat")

- `gen_icon_sources.py` writes every SVG in `src/` (icons, Android layers, picker previews, the red cat logo).
- The PNGs in `ios/`, `android/` and `assets/app_icons/` were rendered from these SVGs with VectorCraft (`document.export`, PNG, `scale = pixels / 1024`).

| Icon | Light / day | Dark / night |
|---|---|---|
| Auto (default) | `red`: white cat on red | `midnight`: orange cat on midnight blue |

The picker also offers `red`, `midnight`, `cream` (black cat on cream) and `black` (cream cat on black).

## Where the icons live

- **iOS:** `AppIcon` is the default icon, with light (red), dark (midnight) and tinted versions; iOS 18 and later switch between them with the system appearance. `AppIcon-Red`, `AppIcon-Midnight`, `AppIcon-Cream` and `AppIcon-Black` are alternate icons, listed in the build setting `ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES`.
- **Android:** adaptive icons live in `mipmap-anydpi-v26`, and `mipmap-night-anydpi-v26` holds the dark-mode version of the default icon. The night version only shows on launchers that read `-night` resources. Each icon has its own launcher activity (`MainActivity`, `Icon*Activity`), and `AppIconSwitcher.kt` turns exactly one of them on when the app goes to the background.
- **Logo:** the vector widget is in `lib/ui/cat_logo.dart`; the files are `design/logo/neingag-cat-red.{svg,png}`.
