# Lock Screen video

[Orla](../README.md) can use your desktop video as the system wallpaper and screen saver on **macOS 26 Tahoe**. The feature is in beta and off by default. Desktop playback remains available on macOS 13 and later.

> [!IMPORTANT]
> Anyone near your locked Mac can see the video. Choose a clip that’s safe to show on **every display**, including external monitors.

## Set it up

1. Click Orla’s menu bar icon and choose a local MOV, MP4, or M4V file. Wait for the preview.
2. Quit **System Settings** with **⌘Q**. Keep it closed while Orla makes changes so it won’t overwrite them.
3. Open **Settings** in Orla, turn on **Show on Lock Screen (Beta)**, and click **Enable Lock Screen Video**.
4. Wait for **Preparing Lock Screen video…** to disappear. You can click **Cancel** during conversion.
5. Press **Control + Command + Q** to lock your Mac. Unlock it as usual.

macOS controls when the animation starts and stops. A short clip can eventually settle on a still frame. Orla leaves the lock timer, password requirements, and FileVault startup screen unchanged.

## What happens next

| When you… | On the desktop | On the Lock Screen |
| --- | --- | --- |
| Choose another video in Orla | The loop switches once preparation succeeds. | Orla replaces the previous copy. |
| Pause, switch between Fill and Fit, or change displays | Orla applies the new setting. | macOS keeps its own playback and framing on all displays and Spaces. |
| Quit Orla | The loop stops, revealing the system wallpaper. | The video stays selected. |
| Turn off the switch | The desktop loop continues. | Orla restores your previous selections wherever its video is still selected. |
| Click **×** in the main panel | Orla stops playback and forgets the file. | Orla also turns off Lock Screen video. |

## Files and privacy

Orla creates a silent HEVC Main 10 movie and a thumbnail on your Mac. It repeats short clips to cover about one minute, up to 120 plays. Long clips can take more time and disk space to prepare. Your source file stays unchanged and Orla uploads nothing.

Orla registers these files in your account’s Aerial catalog, links the system wallpaper and screen saver, and reloads the wallpaper service for your session. This needs no administrator privileges. The catalog format is undocumented and can change with a macOS update.

## Restore your wallpaper

**Before uninstalling Orla**, quit System Settings and turn off **Show on Lock Screen (Beta)** in Orla. If you already quit Orla, reopen it first. Orla removes the prepared movie and thumbnail and restores the wallpaper and screen saver choices it replaced. It keeps any new choices you made separately in System Settings.

If restoration fails, keep Orla installed and leave its backup at `~/Library/Application Support/Orla/LockScreen/WallpaperBackup.plist`. Quit System Settings and try turning the switch off again. If macOS couldn’t reload the wallpaper service, sign out and back in before retrying.

## Troubleshooting

| What you see | What to try |
| --- | --- |
| The switch is missing or disabled | Enabling the feature requires macOS 26 Tahoe and a loaded video. Wait for the preview to appear. |
| Preparation fails | Check free disk space and try a short 1080p clip. If Orla reports missing video layers, the Mac’s encoder couldn’t produce the HEVC temporal layers required for unlocking. You can still use desktop playback. |
| Your selection changed or disappeared after an update | A catalog refresh can reset the selection. Quit System Settings, turn the switch off, then enable it again. If Orla reports an unfamiliar catalog, leave the feature off. |

If the issue persists, [report a bug](https://github.com/chr0nu5/orla/issues/new/choose) with the exact message, macOS version, Mac architecture, and whether it happened on the first or a later lock. Leave out personal footage, file paths, and the backup.
