# Third-party notices

Clearsill is licensed under the GNU General Public License, version 3 only (see
`LICENSE`). It includes or adapts work from the projects below, and each source
file names its origins in its header. All adaptations were made in December 2026.

Clearsill is not affiliated with or endorsed by any of these projects. Problems
with Clearsill should be reported to Clearsill, not to them.

## Projects whose code or data is used

| Project | Licence | Licence text | Revision studied |
| --- | --- | --- | --- |
| [Lunarion31/Sweep](https://github.com/Lunarion31/Sweep) | GPL-3.0 | `LICENSE` | `3c6038db52` |
| [tw93/Mole](https://github.com/tw93/Mole) | GPL-3.0 | `LICENSE` | `b3b4000aea` |
| [iliyami/MacSai](https://github.com/iliyami/MacSai) | BSD 3-Clause | `LICENSES/BSD-3-Clause-MacSai.txt` | `8f6b2852b0` |
| [yagcioglutoprak/dusty](https://github.com/yagcioglutoprak/dusty) | MIT | `LICENSES/MIT-dusty.txt` | `91dbef751c` |
| [Alyetama/Sweep](https://github.com/Alyetama/Sweep) | MIT | `LICENSES/MIT-Alyetama-Sweep.txt` | `12f5e89c4b` |
| [momenbasel/PureMac](https://github.com/momenbasel/PureMac) | MIT | `LICENSES/MIT-PureMac.txt` | `72cefe9e21` |
| [yellowstudio-labs/mintify-app](https://github.com/yellowstudio-labs/mintify-app) | MIT | `LICENSES/MIT-Mintify.txt` | `06dab2cadd` |
| [HeminWon/CleanMyMac](https://github.com/HeminWon/CleanMyMac) | MIT | `LICENSES/MIT-HeminWon-CleanMyMac.txt` | `6a66c755d5` |

### What was used

- **Lunarion31/Sweep**: `ProjectFolder.swift` is derived from `Sources/SweepCore/ProjectFolders.swift`: the project kinds, folder names and required manifests. Reorganised as a rule table and moved to another file walker. The black and white interface with charts made of cells was inspired by the look of Sweep; that code, in `DotField.swift` and `Theme.swift`, was written for Clearsill.
- **tw93/Mole**: The security vendor identifiers in `ProtectedApps.swift` are from `lib/core/app_protection_data.sh`. Translated from shell to Swift and shortened. “Mole” is a trademark of its project; Clearsill is not affiliated with it.
- **iliyami/MacSai**: `Treemap.swift` is derived from `Sources/MacCleanKit/SquarifiedTreemap.swift`. The resolved-path check in `SafetyPolicy.swift` follows the approach of `SafetyGuard.swift`.
- **yagcioglutoprak/dusty**: The locations in `CleanupCatalog.swift` are based on `CleanupTargetRegistry.swift`. The allowlist approach in `SafetyPolicy.swift` follows `SafetyValidator.swift`, and grouping memory by app follows `AppMemory.swift`.
- **Alyetama/Sweep**: `NameMatching.swift`, `LibraryFolder.swift` and `AppInventory.swift` are adapted from `Sources/Sweep/Scanner.swift`.
- **momenbasel/PureMac**: The file identity check in `FileMeasurement.swift` and the rules on hard links, cloud files and the kept copy in `FileFinder.swift` follow `DuplicateFinder.swift`.
- **yellowstudio-labs/mintify-app**: Reading memory statistics in `MemoryMonitor.swift` follows `SystemStatsHelper.swift`.
- **HeminWon/CleanMyMac**: The simulator and CocoaPods tasks in `Maintenance.swift`, and some Xcode locations, come from `cleanmymac.sh`.

The licence file of HeminWon/CleanMyMac still contains the placeholders
`[year] [your name or organization]`. It is reproduced here unchanged.

## Projects that contributed ideas only

- **[mythkiven/MacBroom](https://github.com/mythkiven/MacBroom)**: grading items by
  risk, comparing duplicates in stages, and flagging startup items whose program
  is missing. Its README says it is under the MIT License, but the repository
  studied contained neither source code nor a licence file, so nothing was copied.

## Reviewed and not used

- **CartwrightHook/ccleaner-ultimate-zen**: the repository contained only a README
  with no source code and no licence. Nothing from it is used, and it is not
  linked here because it directs visitors to a download on an unrelated site.

## Published algorithm

- Mark Bruls, Kees Huizing and Jarke J. van Wijk, “Squarified Treemaps”, 2000.
