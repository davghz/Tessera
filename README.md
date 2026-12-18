# Tessera

A classic `.theme` icon & UI theming engine for **iOS 15** (jailbroken, Dopamine rootless).
Loads Anemone/WinterBoard-style `.theme` folders — icons, masks, overlays, shadows, UI images —
from `/var/jb/Library/Themes` and `/var/mobile/Library/Tessera/Themes`.

Tap **Tessera** on the Home Screen to manage themes directly in the app. The same controls and saved selection are available in **Settings → Tessera**. Themes can replace the launcher icon using the bundle identifier `com.davgz.tessera`.

In **Themes**, drag to set priority and tap a theme to see switches for its installed artwork. Turn off a theme’s dock, wallpaper, or another item to let the next enabled theme supply it. iOS supplies the original appearance when the stack has no match. App Icons also controls the theme’s icon effects and live clock, which have individual switches when present. Tap **Done**, then **Apply**. Upgrading carries your previous global switch choices into each installed theme.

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
