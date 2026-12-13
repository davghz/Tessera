# Tessera

A classic `.theme` icon & UI theming engine for **iOS 15** (jailbroken, Dopamine rootless).
Loads Anemone/WinterBoard-style `.theme` folders — icons, masks, overlays, shadows, UI images —
from `/var/jb/Library/Themes` and `/var/mobile/Library/Tessera/Themes`.

## Build (on-device)
Built on the phone with `clang-16` + theos (`iPhoneOS15.6.sdk`), like a standard rootless tweak:

```sh
make package        # -> packages/com.davgz.tessera_<version>_iphoneos-arm64.deb
```

Requires: Helix (`com.davghz.helix`), PreferenceLoader, iOS 15.x. See `control` for dependencies.

## Layout
- `core/` — theme store, format, icon matching/compositing, calendar/clock styling
- `tweak/` — SpringBoard icon hooks
- `prefs/` — the PreferenceLoader settings bundle
- `layout/`, `Makefile`, `control`, `Tessera.plist` — packaging
