<p align="center">
  <img src="docs/orla.jpg" width="940" alt="Orla — Video wallpapers for macOS. A menu bar panel with a drop target for MOV, MP4, and M4V videos.">
</p>

<p align="center">
  <a href="https://github.com/chr0nu5/orla/releases/latest/download/Orla.zip"><strong>Download Orla for Mac ↓</strong></a>
  &nbsp; · &nbsp;
  <a href="docs/lock-screen.md">Lock Screen guide</a>
  &nbsp; · &nbsp;
  <a href="https://github.com/chr0nu5/orla/releases">Release notes</a>
  &nbsp; · &nbsp;
  <a href="#build-from-source">Build from source</a>
</p>

<p align="center">
  <a href="https://github.com/chr0nu5/orla/actions/workflows/ci.yml"><img src="https://github.com/chr0nu5/orla/actions/workflows/ci.yml/badge.svg?branch=main" alt="Build and test status"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-55516D?logo=apple&logoColor=white" alt="macOS 13 or later">
  <img src="https://img.shields.io/badge/Apple_silicon_%2B_Intel-6957AE" alt="Apple silicon and Intel">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-426E70" alt="MIT license"></a>
</p>

**Orla plays a local video behind your desktop icons.** Drop a MOV, MP4, or M4V file on the menu bar icon and it loops silently across your displays. On macOS Tahoe, you can also [show the same video on your Lock Screen](#lock-screen-video).

Orla is free and open source. It runs locally with no accounts, ads, analytics, or subscriptions.

## Get started

1. Download [Orla.zip](https://github.com/chr0nu5/orla/releases/latest/download/Orla.zip), unzip it, and move **Orla.app** to Applications.
2. Open Orla. Look for the **play icon in the menu bar**. Orla stays out of the Dock.
3. Drag a video onto the icon or click it and select **Choose Video…**.

> [!IMPORTANT]
> The universal app runs on Apple silicon and Intel Macs with **macOS 13 Ventura or later**. The release is ad hoc signed and has not been notarized by Apple. If macOS blocks the first launch, review [Apple’s instructions](https://support.apple.com/en-us/102445). Only choose **Open Anyway** in **System Settings → Privacy & Security** if you trust the download.

<details>
<summary>Verify the downloaded ZIP</summary>

Download [Orla.zip.sha256](https://github.com/chr0nu5/orla/releases/latest/download/Orla.zip.sha256) alongside the ZIP. From the folder containing both files, run the following command.

```sh
shasum -a 256 -c Orla.zip.sha256
```

An exact match prints `Orla.zip: OK`. The checksum checks file integrity. It does not authenticate the publisher.
</details>

## Make it yours

| In the panel | What it does |
| --- | --- |
| **Pause** or **Resume** | Freeze the current frame or keep playing. Orla remembers your choice across launches. |
| **Change…** | Pick another video. Orla checks that it can decode a frame before switching. |
| **×** | Stop playback, restore previous system selections if needed, and forget the video. Your original file stays on disk. |
| **Settings → Fill / Fit** | Fill the screen by cropping the edges, or show the entire frame with black bars where needed. |
| **Show on all displays** | Keep every screen in sync. Turn this off for the main display only. |
| **Open at login** | Restore your wallpaper when you sign in. This is off by default. |
| **Show on Lock Screen (Beta)** | Use the same video for the system wallpaper and screen saver across all displays and Spaces on macOS 26 Tahoe. |

With the panel open, use **⌘O** to pick a video, **Space** to pause or resume, **⌘,** for settings, and **⌘Q** to quit.

## Lock Screen video

**New in [Orla 0.2.0](docs/releases/0.2.0.md) · Beta · macOS 26 Tahoe only**

This option is off by default. Choose a clip you’re comfortable showing to anyone who can see your locked Mac.

1. Select a video in Orla and quit **System Settings**.
2. In Orla, open **Settings → Show on Lock Screen (Beta)**. Read the notice and click **Enable Lock Screen Video**.
3. Wait for Orla to finish preparing a silent local copy. Press **Control + Command + Q** to lock your Mac and try it.

macOS controls the animation on the Lock Screen. Orla’s pause, framing, and display settings control desktop playback only. The integration requires a compatible HEVC encoder and uses an undocumented wallpaper catalog that may change with macOS updates.

> [!IMPORTANT]
> Quitting Orla stops the desktop loop. The system wallpaper and screen saver stay active. **Turn the switch off before uninstalling** to restore your previous selections and remove Orla’s copies.

See the [Lock Screen guide](docs/lock-screen.md) for storage, privacy, troubleshooting, and recovery. Orla 0.2.0 was tested through two consecutive lock and unlock cycles on macOS 26.6.2 with Apple silicon.

## Playback and battery

Orla uses one AVFoundation player for all displays and skips audio tracks. It pauses when the displays sleep or your session becomes inactive. Two additional settings pause playback when macOS reports that the desktop is hidden or Low Power Mode is on. Both are enabled by default.

For a lighter workload, start with a 1080p H.264 or HEVC clip at 24 or 30 fps. Power use depends on the codec, frame rate, resolution, and Mac.

## Files and privacy

Use a local **MOV**, **MP4**, or **M4V** file with a video track that macOS can decode. Orla stores the file location and your settings in local preferences. Normal desktop playback reads the original file in place. Only the optional Lock Screen feature makes a separate video copy. Nothing is uploaded. If you move the file or disconnect its drive, choose it again when it’s available.

Orla draws a window behind Finder icons. Desktop clicks still go to Finder. With the Lock Screen option off, Orla leaves your system wallpaper and screen saver unchanged.

## Build from source

Use a Mac with Xcode 16 or later and Swift 6. There are no third-party package dependencies.

```sh
git clone https://github.com/chr0nu5/orla.git
cd orla
swift test
./scripts/build.sh
open dist/Orla.app
```

Open `Package.swift` in Xcode to edit the project. For desktop integration tests, release packaging, and a guide to the source, see [Contributing](CONTRIBUTING.md).

## Contribute

[Report a bug](https://github.com/chr0nu5/orla/issues/new/choose) or open a pull request. Small improvements to playback, energy use, and accessibility are particularly welcome.

Orla is distributed under the [MIT License](LICENSE).
