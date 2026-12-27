# Contributing to Orla

Orla is a small macOS menu bar app. Keep the path from choosing a file to seeing it on the desktop short. Prefer system frameworks and explain any new dependencies in the pull request.

## Local development

Open `Package.swift` in Xcode 16 or later, or build from a terminal with Swift 6 and the macOS SDK. Run `./scripts/build.sh` for the real app bundle. Use that bundle when checking the menu bar, icon, or login item.

| File | Responsibility |
| --- | --- |
| [Orla.swift](Sources/Orla/Orla.swift) | App lifetime, menu bar, file picker, and Finder drops |
| [ControlPanel.swift](Sources/Orla/ControlPanel.swift) | SwiftUI controls and login item |
| [Wallpaper.swift](Sources/Orla/Wallpaper.swift) | Selection, cancellation, and playback state |
| [Video.swift](Sources/Orla/Video.swift) | Validation, video-only composition, preview, and looping |
| [Desktop.swift](Sources/Orla/Desktop.swift) | Window levels, displays, visibility, and power events |
| [Preferences.swift](Sources/Orla/Preferences.swift) | Local persistence and pause rules |
| [LockScreen.swift](Sources/Orla/LockScreen.swift) | Optional Tahoe integration and user-session wallpaper service reload |
| [LockScreenMovie.swift](Sources/Orla/LockScreenMovie.swift) | Silent, seekable HEVC Main 10 conversion |
| [AerialStore.swift](Sources/Orla/AerialStore.swift) | Scoped wallpaper updates, rollback, and recovery |
| [Horizon.swift](Sources/Orla/Horizon.swift) | SwiftUI artwork used in the panel and app icon |

## Tests

```sh
swift test
ORLA_DESKTOP_TESTS=1 swift test
```

The first command exercises playback policy, local preferences, validation, decoding, orientation, and real looping. The second also exercises the Finder pasteboard, desktop layers, display selection, interrupted loads, restoration, and cleanup. Run it in a logged-in graphical session. It briefly displays test clips behind your desktop icons and uses isolated preferences.

The tiny synthetic media files are checked in. To regenerate them, run `./scripts/fixtures.sh` with FFmpeg and libx264 installed. Building, testing, and running Orla do not require FFmpeg.

For UI changes, verify both light and dark appearances. Try a portrait clip, cover and reveal the desktop, and confirm you can still click Finder icons. If possible, connect a second display, toggle **Show on all displays**, and disconnect it. With Lock Screen video off, quit Orla and check that the original wallpaper returns.

### Lock Screen checks

The [automated tests](Tests/OrlaTests/LockScreenTests.swift) use temporary catalogs and a stub service reload. CI checks installation, replacement, restoration, unrelated user changes, rollback after a failed reload, and rejection of an unfamiliar catalog. Never point these tests at a real user Library.

With `ORLA_DESKTOP_TESTS=1`, a Mac with a compatible encoder also checks the silent HEVC Main 10 movie, thumbnail, and temporal sample groups (`tscl` and `tsas`) used during unlock. Neither test command locks the Mac.

To check actual playback on a Mac running Tahoe, use a test account or record the current wallpaper and screen saver choices first.

1. Follow the [setup guide](docs/lock-screen.md#set-it-up) with a nonprivate clip. Keep System Settings closed.
2. Lock and unlock twice. Check the animation and the transition back to the desktop on both attempts. A movie can play once and fail on the next transition.
3. Quit and reopen Orla. Confirm the switch is still on. Turn it off, then check that the previous wallpaper and screen saver are back.
4. Report the macOS version, architecture, clip format, and result. Keep user manifests, wallpaper backups, and personal footage out of the repository.

For background on the experimental integration, see [Apple’s overview of aerial wallpapers](https://support.apple.com/guide/mac-help/choose-your-desktop-picture-mchlp3013/mac), [CaveWall’s notes on linked wallpaper selections](https://github.com/Vahsir7/cavewall#system-wallpaper-internals), and [AlexisBCD’s analysis of the unlock transition](https://github.com/AlexisBCD/macos-custom-video-wallpaper-fix). Orla uses AVFoundation to generate the movie and checks the temporal groups before changing the catalog.

## Pull requests

Run the tests, describe the change, and mention your macOS version and Mac architecture. Include screenshots for UI work. Please keep personal videos, absolute user paths, build products, and credentials out of commits.

## Publishing a release

1. Update `CFBundleShortVersionString` and increment `CFBundleVersion` in `Resources/Info.plist`. Write the release notes in `docs/releases/<version>.md`.
2. Run both test commands and `./scripts/package.sh`. Check the extracted app and confirm the checksum with `cd dist && shasum -a 256 -c Orla.zip.sha256`.
3. Merge the changes into `main` and wait for the [workflow](https://github.com/chr0nu5/orla/actions/workflows/ci.yml) to pass.
4. Create and push an annotated tag matching the short version, such as `v0.2.0`. A tag push publishes a public GitHub Release.
5. Download the published ZIP and checksum. Verify the checksum, extract the app, and confirm its version, signature, and both architectures.

The workflow runs Swift tests on Apple silicon and Intel, builds a universal app, verifies the extracted signature and both architectures, then checks the tag against the bundle version. Only the final release job can write to repository contents. It publishes `Orla.zip` and `Orla.zip.sha256` with the release notes.

The current package uses ad hoc signing. Keep the installation notice in the README and release notes accurate if signing or notarization changes.
