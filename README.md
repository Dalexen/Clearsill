<p align="center"><img src="site/images/icon.png" width="128" alt="Clearsill icon"></p>
<h1 align="center">Clearsill</h1>
<p align="center">A native macOS cleanup utility that shows you everything first and only ever uses the Trash.</p>
<p align="center">
  <a href="https://clearsill.pages.dev"><b>Website</b></a> ·
  <a href="https://github.com/Dalexen/Clearsill/releases/latest"><b>Download</b></a> ·
  <a href="THIRD_PARTY_NOTICES.md"><b>Credits</b></a>
</p>

<picture>
  <source srcset="site/images/overview-light.webp" media="(prefers-color-scheme: light)">
  <img src="site/images/overview-dark.webp" alt="The Overview screen: a grid of coloured dots showing what fills the disk, and the results of three scans">
</picture>

Clearsill is written in Swift and SwiftUI. It uses Liquid Glass on macOS 26 and
later, and standard materials on macOS 14 and 15. The interface is black and white, and
colour is kept for the charts. It follows Reduce Motion, and has a light and a dark
appearance. It makes no network connections.

## Download

| Your Mac | File |
| --- | --- |
| Apple silicon (M1 or later) | [Clearsill-Apple-Silicon.dmg](https://github.com/Dalexen/Clearsill/releases/latest/download/Clearsill-Apple-Silicon.dmg) |
| Intel | [Clearsill-Intel.dmg](https://github.com/Dalexen/Clearsill/releases/latest/download/Clearsill-Intel.dmg) |

Requires macOS 14 or later. Open the disk image and drag Clearsill to Applications.

**The first time you open it**, macOS says it can't verify the app, because this
build is not notarized by Apple. Click **Done**, open **System Settings › Privacy &
Security**, and click **Open Anyway**. If you would rather not, you can
[build it yourself](#build-it-yourself).

## What it does

| Tool | Purpose |
| --- | --- |
| **Junk** | App and browser caches, developer files, logs, old installers |
| **Project Builds** | `node_modules`, `target`, `.build` and similar, in projects untouched for 30 days |
| **Uninstaller** | An app together with the files it created |
| **Leftovers** | Files of apps that are no longer installed |
| **Large Files** | The largest of your own files |
| **Duplicates** | Files with identical content. One copy is always kept |
| **Storage Map** | What uses the space in any folder, as a map |
| **Startup Items** | Programs that start by themselves, and those whose program is missing |
| **Memory** | Memory used by each app with its helpers, and a normal Quit |
| **Maintenance** | Cleanup commands of Xcode, Homebrew, CocoaPods and Quick Look |
| **History** | Everything Clearsill moved to the Trash, with Put Back |

There is also a menu bar item, and a command line tool at
`Clearsill.app/Contents/Helpers/clearsill-cli`.

## How it protects your files

- **It has no code that deletes files.** Items move to the Trash, and the space is
  freed when you empty it. Maintenance is the exception: it runs other tools'
  commands, which can't be undone, and says so before each one.
- **A rule has to allow each item.** Junk can only be a location in
  [one readable list](Sources/ClearsillCore/CleanupCatalog.swift).
- **Some places are off limits**, including keychains, Mail, Messages, iCloud Drive,
  device backups and SSH keys.
- **Items are checked again before each move.** A file that changed after the scan, is
  reached through a symbolic link, or belongs to an open app stays where it is.
- **Only items graded Safe are selected for you** in Junk. In the Uninstaller, all of
  the chosen app's files are selected. In Duplicates, all but the oldest copy are.

[docs/SAFETY.md](docs/SAFETY.md) explains each rule and its limits.

## Limits

- It never asks for an administrator password, so it can't remove files owned by the
  system, or background services an app installed for all users.
- Files cloned by APFS share storage. Removing one can free less than the size shown.
- It is not a malware scanner.

## Build it yourself

You need Xcode 26 or later.

```bash
git clone https://github.com/Dalexen/Clearsill.git
cd Clearsill
swift test
scripts/package.sh arm64     # or x86_64
```

To try it without touching your files, create a folder of made-up data:

```bash
scripts/make-demo-home.sh /tmp/clearsill-demo
CLEARSILL_HOME=/tmp/clearsill-demo build/arm64/Clearsill.app/Contents/MacOS/Clearsill
```

[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) describes how the code is organised.

## Credits

Clearsill builds on the work of these projects:
[Lunarion31/Sweep](https://github.com/Lunarion31/Sweep) and
[tw93/Mole](https://github.com/tw93/Mole) (GPL-3.0),
[iliyami/MacSai](https://github.com/iliyami/MacSai) (BSD 3-Clause), and
[yagcioglutoprak/dusty](https://github.com/yagcioglutoprak/dusty),
[Alyetama/Sweep](https://github.com/Alyetama/Sweep),
[momenbasel/PureMac](https://github.com/momenbasel/PureMac),
[yellowstudio-labs/mintify-app](https://github.com/yellowstudio-labs/mintify-app) and
[HeminWon/CleanMyMac](https://github.com/HeminWon/CleanMyMac) (MIT).
[mythkiven/MacBroom](https://github.com/mythkiven/MacBroom) contributed ideas.

[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) lists exactly what came from each, and
[LICENSES](LICENSES) has their licence texts. Clearsill is not affiliated with or
endorsed by any of them, nor with MacPaw's CleanMyMac.

## Licence

[GPL-3.0-only](LICENSE), as required by the GPL-3.0 code it includes.
