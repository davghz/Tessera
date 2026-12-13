# Tessera

A classic `.theme` icon & UI theming engine for **iOS 15** (jailbroken, Dopamine rootless).
Loads Anemone/WinterBoard-style `.theme` folders — icons, masks, overlays, shadows, UI images —
from `/var/jb/Library/Themes` and `/var/mobile/Library/Tessera/Themes`.

Tap **Tessera** on the Home Screen to open its pane in Settings. Themes can replace the launcher icon using the bundle identifier `com.davgz.tessera`.

Under **Theme Artwork**, switch **App Icons**, **Wallpaper**, or **Dock** on or off independently, then tap **Apply**. All three start on when upgrading. To use themed icons with your own wallpaper and the iOS dock, leave only **App Icons** on in this section.

On the iOS 15 Home Screen, Tessera selects a cellular PNG for each strength from 0 to 4. For example, `UIImages/ColorOnGrayShadow_3_Bars@3x.png` supplies three bars.

## Build (on-device)
Built on the phone with `clang-16` + theos (`iPhoneOS15.6.sdk`), like a standard rootless tweak:

```sh
make package        # -> packages/com.davgz.tessera_<version>_iphoneos-arm64.deb
```

Requires: Helix (`com.davghz.helix`), PreferenceLoader, iOS 15.x. See `control` for dependencies.

## Layout
- `core/` — theme store, format, icon matching/compositing, calendar/clock styling
- `tweak/` — SpringBoard icon hooks
- `launcher/` — Home Screen app and icon artwork
- `prefs/` — the PreferenceLoader settings bundle
- `layout/`, `Makefile`, `control`, `Tessera.plist` — packaging
