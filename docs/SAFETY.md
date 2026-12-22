# How Clearsill decides what may be removed

All removals go through `Cleaner` (`Sources/ClearsillCore/Cleaner.swift`), which moves
items to the Trash. Before each move it makes three checks:

1. **No app that owns the item is open.** An open app may be writing to its cache.
2. **`SafetyPolicy` allows the path.** See below.
3. **It is the item that was scanned.** The volume, file number and type must match.
   For files, so must the size and modification date.

An item that fails a check stays in place, and the reason is shown. The others continue.

## The rules in SafetyPolicy

The policy refuses a path unless a rule allows it. In order, it refuses:

1. Paths that are relative, or contain `..` or a null character.
2. Symbolic links, and paths that pass through one. Otherwise a link could redirect a
   removal from a cache to your documents.
3. The home folder, its direct subfolders, the direct subfolders of `~/Library`, and
   the places in `SafetyPolicy.sealed`. Outside the home folder, everything except apps
   in an applications folder.
4. Folders you excluded, and folders that contain one of them.
5. Anything the item's scope does not allow:

| Scope | What it allows |
| --- | --- |
| Catalogue | Paths that match a pattern of that entry in `CleanupCatalog` |
| Project build | Folders whose project is proven by a manifest or marker file |
| User file | Single files outside `~/Library`, hidden folders and packages |
| Application | Apps that are not part of macOS and not security software |
| Application data | Library items whose name belongs to that app |
| Startup item | Property lists directly in `~/Library/LaunchAgents` |

## Duplicates

A copy is moved only if another copy stays, and both files still have the same SHA-256
when read again at that moment.

## Putting items back

`History` records where each item was and where it went. It moves items only from the
Trash, only to your home folder or an applications folder, and never over an existing file.

## Known limits

- Another program could change a file in the instant between the last check and the move.
  The item would still be in the Trash.
- Leftovers are recognised by name. Check them before removing them: an app kept where
  Spotlight can't find it would look as if it were not installed.
- Rebuilding caches takes time, and downloading packages again needs a connection.
- Maintenance runs other tools' commands. They follow those tools' rules, not these.
