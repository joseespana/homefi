# HomeFi for iPhone

A native SwiftUI app (`apps/ios`) on the same Rust core as the CLI, the
desktop and Android: `homefi-ffi` is built as a static library for iPhone and
the simulator, packed into `HomefiCore.xcframework`, and UniFFI generates the
Swift bindings (`HomefiCore.swift`). Private project: it is only installed by
hand from a Mac, never published.

## Build

Requirements: Xcode (iOS 17+ SDK), XcodeGen (`brew install xcodegen`), Rust with
`rustup target add aarch64-apple-ios aarch64-apple-ios-sim`.

```bash
make ios          # core + Xcode project, opens Xcode
make ios-sim      # command-line simulator build (no signing)
```

- `apps/ios/project.yml` is the source of truth; `HomeFi.xcodeproj` and
  `apps/ios/Core/` are generated and not committed.
- Xcode runs `scripts/build-core.sh` before every build (debug core for Debug,
  release for Release), in a clean environment so Xcode's SDK variables do not
  reach cargo.
- Only arm64 (iPhones and Apple-silicon simulators).
- Debug builds accept `-HomeFiDemo` (plays the first song and opens the
  player) and any setting as `-<key> <value>` (e.g. `-mascot_dance RUNNING`)
  for simulator screenshots.

## Installing on an iPhone (by hand)

1. Xcode → Settings → Accounts: add the Apple ID.
2. Open the project, target HomeFi → Signing & Capabilities → Team: the
   Apple ID's team.
3. Connect the iPhone by cable, trust the Mac, and turn on
   Settings → Privacy & Security → **Developer Mode** (it restarts).
4. Pick the iPhone as the destination and Run (⌘R). The first time, the
   iPhone asks to trust the developer: Settings → General → VPN & Device
   Management.

With a free Apple ID the app stops opening after **7 days** (run it from
Xcode again to renew it) and the account can sign up to 3 apps per device.
A paid Apple Developer account makes it last a year.

## Music on the iPhone

The app's Documents folder is shared: Finder → the iPhone → Files → HomeFi
(drag folders there), or the Files app → On My iPhone → HomeFi. Pull down in
the Library to rescan. Tidal streams through the core into the caches folder
(2 GB cap).

## State

Done (December 2026, not yet tried on a real iPhone): five tabs (Home, Library,
Search, Train, Downloads; Settings from the gear). Home with recents and the
Train card; library with .m3u and HomeFi playlists; Tidal with the personal-use
notice before signing in, collection, full search, artist / album / playlist
pages, paging and album versions; downloads to Files › HomeFi › Downloads;
player with the 8 layouts and retro skins, progress styles, queue editing,
shuffle / repeat, output picker, lyrics (normal and karaoke); songs Tidal only
offers in Dolby Atmos are skipped with a note; ride mode (My rides, setup, AI
chat, preview with the mountain, ride screen with cues, callouts and karaoke,
summary, bike settings and calibration, offline rides; the ride screen also
turns sideways); AI with your own key in the iOS Keychain and the spending
guard; the mascot; English and Spanish.

Pending (to match Android): ride on the TV, AI playlists (chat, party,
concert), Sound / EQ, DJ, shared control, audio analysis for the mascot (fixed
120 BPM), crossfade (ride songs change with a cut), CarPlay. Swift does not
cancel a running Rust call: a cancelled build or download finishes in the
background and its result is ignored.
