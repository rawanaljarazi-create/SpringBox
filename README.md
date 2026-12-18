# SpringBox

**Virtual SpringBoard + Containerized Sileo + Filza** for iOS 17+ (arm64, zero external dependencies).

## Features
- **Virtual SpringBoard:** Full-screen custom live Status Bar (real battery & Zeppelin custom carrier), 7 built-in wallpapers + Photos picker, swipeable pages with **Cylinder Reborn** 3D scroll effects (Cube Outside/Inside, Spin, Wheel, Page Fade, Hinge, Vortex), Jiggle Mode, configurable Dock (4–6 icons, FloatingDockPlus), Lock Screen (**Jellyfish / Kalm / Neon** clock), Control Center (**Prysm / GlassCC**, real brightness slider, Lock, Respring), and classic Apple 12-spoke Respring animation.
- **Containerized Sileo:** 5-tab Sileo UI (Featured, News, Sources, Packages, Search) with live Queue terminal. Includes the offline **SpringBox Official** repo (10 live tweaks + 4 Snowboard themes) AND a real APT repository engine (pre-loaded with Chariz & Havoc, add any custom APT repo URL) + real sandboxed `.deb` extractor (`ar` + `zlib` gzip + LZMA + pure-Swift USTAR/PAX `tar`) unpacking into `<Documents>/var/jb/` with automatic Snowboard `IconBundles/*.png` theme detection.
- **Filza Container Browser:** Browse `/var/jb/`, preview PNGs/JSON/plists/Mach-O hex dumps, create folders, delete files, and export any `.deb`/`.dylib` via the iOS Share Sheet.
- **Built-in Mini-Apps:** Settings (tweak preference panes), NewTerm Terminal (`/var/jb` shell), Calculator, and Notes, plus URL scheme launchers for real iPhone apps.

## Building an Unsigned IPA (macOS / GitHub Actions)
```bash
brew install xcodegen
xcodegen generate
xcodebuild -project SpringBox.xcodeproj -scheme SpringBox -configuration Release -sdk iphoneos -arch arm64 -derivedDataPath build CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGNING_IDENTITY="" build
mkdir -p Payload && cp -R build/Build/Products/Release-iphoneos/SpringBox.app Payload/
zip -r -9 SpringBox.ipa Payload
```

## Building on Linux with xtool (no Mac / no Xcode needed)

The repo is also an [xtool](https://github.com/xtool-org/xtool) SwiftPM project (`Package.swift` + `xtool.yml`).
`project.yml` is kept unchanged, so the XcodeGen/Xcode build above still works.

1. Install Swift for Linux (e.g. via [swiftly](https://www.swift.org/install/linux/)) and xtool:
   ```bash
   curl -sSL -o xtool.AppImage https://github.com/xtool-org/xtool/releases/latest/download/xtool-x86_64.AppImage
   chmod +x xtool.AppImage && sudo mv xtool.AppImage /usr/local/bin/xtool
   ```
2. One-time: download `Xcode.xip` from <https://developer.apple.com/download/all/?q=Xcode> (free Apple ID login) and install the Darwin SDK:
   ```bash
   xtool sdk install /path/to/Xcode.xip
   ```
3. Build the unsigned IPA:
   ```bash
   xtool dev build --ipa -c release
   # output: xtool/SpringBox.ipa
   ```

Notes:
- `Resources/Info.plist` uses literal values instead of Xcode build-setting variables (`$(PRODUCT_NAME)` etc.), because xtool copies the plist as-is. Xcode builds are unaffected.
- xtool does not compile asset catalogs, so the app icon comes from `iconPath` in `xtool.yml` (copied in as `AppIcon.png`).
- Bundle ID: `com.hashem.SpringBox`.
