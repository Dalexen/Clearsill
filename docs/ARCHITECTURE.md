# Architecture

Clearsill is a Swift package with three products and no dependencies.

| Folder | Contents |
| --- | --- |
| `Sources/ClearsillCore` | Scanning, safety rules, removal and history. No interface |
| `Sources/Clearsill` | The SwiftUI app |
| `Sources/clearsill-cli` | The command line tool |
| `Tests/ClearsillCoreTests` | Tests, which run in disposable home folders |
| `scripts` | Icon, packaging and demo data |
| `site` | The website, deployed by Cloudflare Pages |

## From scan to Trash

```
JunkScanner, AppInventory, FileFinder, StartupItems
        │  ScanItem: path, size, risk, scope, file identity
        ▼
ReviewModel ── the user selects items
        ▼
Cleaner ── SafetyPolicy, file identity, open apps
        ▼
Trash and History
```

A `ScanItem` carries the scope that justified listing it. Scanners check it against
`SafetyPolicy`, so nothing is offered that would be refused, and `Cleaner` checks again.

## Conventions

- **`Locations` is passed in.** Code never asks the system for the home folder directly,
  which lets tests and demos use a stand-in.
- **`FileWalker` does all folder walks.** It is built on `fts`, does not follow symbolic
  links and does not cross volumes.
- **`CommandRunner` starts all other programs**, by absolute path and without a shell.
- **Liquid Glass is in `Glass.swift`** together with its fallback. It is used for
  floating controls, not for lists.
- **Colour means data.** Surfaces, buttons and text use the black and white of
  `Theme.swift`. The chart colours there are in a fixed order, chosen to stay apart with
  common colour blindness. Past the eighth, a series is grey.
- **Charts are a `DotField`**, which redraws only while something moves. Always give the
  same figures as text beside it, because it is hidden from VoiceOver.
- **Motion respects Reduce Motion.** Use `entrance()` for content that appears.
- **Adapted code names its origin** in the file header. Keep those headers, and update
  `THIRD_PARTY_NOTICES.md` when adding to them.

## Adding a cleanup location

Add a `CleanupTarget` to `CleanupCatalog.all`. Patterns start with `~/`, and `*` matches
within one path component. Use `.safe` only if the owning app rebuilds the files by
itself, and list the app in `owners` if it must be closed. The tests check that each
pattern stays out of protected places and is found by a scan.

## Architectures and signing

`scripts/package.sh` builds one architecture at a time. SwiftPM records the deployment
target as the SDK version, which would switch off the current macOS design, so the script
corrects it with `vtool` before signing. Set `SIGN_IDENTITY` to sign with a Developer ID.
