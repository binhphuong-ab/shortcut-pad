# Shortcut Pad

A macOS desktop widget that runs 4 Shortcuts from a clean 2×2 grid — no empty
slots, unlike the built-in Shortcuts Folder widget on macOS 27.

- **Medium / small** widget, exactly 4 tiles
- Tap a tile → the shortcut runs in the background (Shortcuts app doesn't open)
- Right-click widget → **Edit "Shortcut Pad"** to pick the shortcut for each tile
  (or **— Trống —** to leave it empty)
- Tiles are stored by shortcut **ID**: rename a shortcut and its tile follows
  the new name; delete it and the tile (and the edit sheet) goes empty within
  seconds
- Dark theme with dark-green tiles; readable in the unfocused (accented) desktop style

## How it works

```
widget tile ──RunShortcutIntent──▶ widget (sandboxed)
                                    └─ opens shortcutpad://run?id=…&name=…
                                         ▼
                              ShortcutPad.app (helper, no UI, login item)
                                    └─ /usr/bin/shortcuts run <id>
```

- `RunShortcutIntent` lives in `Shared/` and is compiled into **both** targets:
  the system looks up an interactive widget's intent metadata in the
  containing app, so an extension-only intent is silently dropped.
- The helper stays running (login item), polls
  `shortcuts list --show-identifiers` every 3 s (~10 ms) and, when it changes,
  writes `[{id, name}]` into the widget's container and reloads the widget.
- Each tile is a `ShortcutEntity` (AppEntity): the system stores only its ID
  and asks `entities(for:)` for the current name, so deleted shortcuts resolve
  to nothing and renamed ones show their new name.
- When another app is focused, macOS renders the widget in `accented` mode,
  which flattens each layer to one tint and ignores opacity — tiles switch to
  outline-only there.

## Build

Requires Xcode (signed in with an Apple ID; a free Personal Team is enough).

```bash
./build.sh
```

Builds, signs automatically, installs to `/Applications`, registers the
widget, and unregisters the build copy (xcodebuild registers it with
LaunchServices, where it would otherwise answer `shortcutpad://` and become the
login item). Then: right-click desktop → **Edit Widgets…** → search "Shortcut Pad".

Apple Silicon only (arm64), macOS 26+.
