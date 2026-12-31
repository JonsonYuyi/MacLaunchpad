# MacLaunchpad

**English** · [简体中文](README.zh-CN.md)　 / 　[Website](https://jonsonyuyi.github.io/MacLaunchpad/index.en.html) · [Download for Mac (M-series)](https://github.com/JonsonYuyi/MacLaunchpad/releases) · [Install](INSTALL.txt) · [Changelog](CHANGELOG.md)

Open the Dock icon, swipe to the page you remember and launch an app. MacLaunchpad brings the classic grid back to macOS with Swift and AppKit. If your old Launchpad database is still readable, it can bring your folders and page order along too.

**macOS 15+ · Apple silicon (M-series) · English & Simplified Chinese · GPL-3.0-only**

Intel Macs are not currently supported.

![MacLaunchpad showing the first of two pages, with Studio at the top right](docs/images/home-en.png)

| Inside Studio | Type “Note” to search |
| :--- | :--- |
| [![An open folder containing eleven sample apps](docs/images/folder.png)](docs/images/folder.png) | [![Three matches, Notes, Notebook and Notepad](docs/images/search.png)](docs/images/search.png) |

These views use a sample catalog, generated icons and a synthetic background. On your Mac the app shows your installed apps and blurs your desktop picture when a static image is available.

## Install

1. Download the `-arm64.dmg` file and `SHA256SUMS.txt` from the same [release](https://github.com/JonsonYuyi/MacLaunchpad/releases). [Check the checksum](INSTALL.txt) before opening the disk image.
2. Drag MacLaunchpad to Applications, eject the image and launch the installed copy. Drag it from Applications into your Dock to keep it handy.
3. Click empty space or press Esc to dismiss. Press ⌘Q to quit. Open it once after restarting to enable your configured gestures.

> **macOS may block the first launch.** This build is ad hoc signed. It has no Developer ID signature or Apple notarization. If macOS cannot verify the developer or notarization, proceed only if you trust the source and have verified the file. After attempting to open it, follow [Apple’s instructions](https://support.apple.com/en-us/102445) for System Settings → Privacy & Security → Open Anyway. Stop if the checksum differs or macOS reports damage or malware. Keep system protections enabled. You can also [build from source](#build-from-source).

## Choose a language

MacLaunchpad follows the macOS language preference by default. Right-click empty space and choose **Language → English** to switch immediately. Select **System Default** to follow macOS again. The app remembers your choice separately from your layout.

Your existing app and folder names stay as they are. The language of system file dialogs and some system error messages is controlled by macOS.

## Keep your layout

**Before upgrading macOS**　Launch the app while the original layout is available. Check your pages and folders, right-click empty space and choose **Export Layout…**. Save the JSON with your Mac backup. It contains the arrangement only, so keep a separate backup of your apps.

**After upgrading**　MacLaunchpad reuses its own saved layout. On a fresh install it tries a read-only import from the old Launchpad database, then falls back to scanning application folders. Use **Import Layout…** to load an exported JSON file. Without a readable database or a backup, the previous folder structure and order cannot be recovered.

**New or missing apps**　Opening the launcher starts a background scan. Choose **Refresh Apps** (⌘R) to refresh or drag an .app from Finder. A dim icon reserves space for a missing app. Right-click to hide it. After reinstalling and refreshing, choose **Restore Hidden Icons** from the background menu.

## Controls

| Action | How |
| :--- | :--- |
| Change page | Swipe with two fingers, scroll, click a page dot or press ⌘← / ⌘→ |
| Find and launch | Type a display name or filename in Chinese or English. Select with arrows and press Return |
| Organize | Drag beside an icon to insert, or onto another app to make a folder. Click a folder title to rename it |
| Move between pages and folders | Hold at an edge to turn a page. Drag well outside a folder, then hover over another folder without releasing |
| Undo | Press ⌘Z for up to 40 layout edits per session. Esc cancels an active drag |
| Reveal in Finder | ⌘-click an icon or choose **Show in Finder** from its context menu |

To remove an icon from the grid, choose **Hide Icon**. In edit mode, clicking × on an eligible app can prompt you to move the app itself to the Trash. **Layout undo cannot recover a trashed app.**

## Optional four-finger gestures

Four-finger gestures are off by default. Disable the conflicting Apps or Launchpad gesture in System Settings → Trackpad → More Gestures. Right-click empty space in MacLaunchpad and choose **Four-Finger Gestures**. MacLaunchpad leaves your system settings unchanged.

**External Trackpad (Beta)** is unchecked by default. To try a Magic Trackpad, select this option first. If gestures are off, confirm to enable **Pinch to Open, Keep Show Desktop**. Reopen the menu after a few seconds. When it shows “Listening to external trackpad”, try pinching and spreading. If it stays on “Waiting for an external trackpad…”, check the connection. Uncheck the option to stop the trial.

- **Pinch to Open, Keep Show Desktop** keeps macOS Show Desktop enabled. Pinch with your thumb and three fingers to open. Spread inside the launcher to dismiss. Elsewhere the system handles the spread.
- **Pinch to Open, Spread to Close** handles both actions in the app. Use this option if you have already disabled the system Show Desktop gesture.

The first mode briefly compares window IDs and positions to help restore windows moved by macOS. Timing varies with multiple displays and OS updates. If windows stay at the edges, use the system Show Desktop shortcut to restore them. Gestures use undocumented MultitouchSupport and CoreDockSendNotification interfaces, which may change. The Dock works independently.

## Software updates

If you use 0.2.14 or earlier, quit with ⌘Q and manually install 0.2.15 or later once. Your layout and gesture preferences carry over.

Right-click empty space in MacLaunchpad and choose **Update Policy**. Background checks run about once every 24 hours while the app is running.

- **Never Check** turns off background checks. Choose **Check for Updates…** to check manually.
- **Automatically Check and Notify** (default) asks the next time you open the launcher. Downloads start only after you agree.
- **Automatically Check and Install** downloads and verifies updates in the background and installs on quit. Clicking empty space hides the launcher. Press ⌘Q to quit.

MacLaunchpad checks GitHub Pages for release information and downloads packages from GitHub Releases. It verifies signatures on both the feed and the package. Changing the policy may still leave an already prepared update scheduled for installation on quit.

## Local data

No account or telemetry. Update checks never upload your app list, layout or gestures. Touch samples and window positions are processed briefly in memory. Layouts are stored under `~/Library/Application Support/MacLaunchpad/`.

- `layout.json` holds the current layout. Choose **Restore Initial Layout…** to restore the initial snapshot in `original.json`.
- `before-import.json` holds the last layout before replacement.
- Exported layouts may contain app names, folder names and local paths. Keep them out of public repositories and issue reports.

## Build from source

On an Apple silicon Mac with Apple’s Command Line Tools installed, run these commands from the project directory.

```sh
./test.sh
./build.sh
```

The build produces `dist/MacLaunchpad.app`. The deployment target is macOS 15. Individual OS releases may behave differently. There is no Intel build, system App Store progress integration or native uninstall workflow. See [development notes](docs/DEVELOPMENT.md) for tests, demo images and packaging.

The first build downloads and verifies the [Sparkle](https://sparkle-project.org/) update framework. Before distributing a fork, configure your own feed and key as described in the [development notes](docs/DEVELOPMENT.md).

## License and credits

[GNU GPL version 3 only](LICENSE) (`GPL-3.0-only`). This project offers free downloads. Paid redistribution is allowed under the GPL, including the applicable source, notice and licensing requirements. See [NOTICE](NOTICE.txt).

MacLaunchpad is an independent project unaffiliated with Apple. Interface references include [Launchpad’s CMultitouch](https://github.com/zxing258974/Launchpad/tree/main/Sources/CMultitouch) and [yabai’s desktop command](https://github.com/asmvik/yabai/blob/master/src/space_manager.c). [LaunchNext](https://github.com/RoversX/LaunchNext) informed interaction research. The app icon is [drawn in Swift](Tools/Icon.swift).
