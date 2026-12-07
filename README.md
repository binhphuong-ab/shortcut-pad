# Shortcut Pad

A macOS desktop widget that runs 4 Shortcuts from a clean 2×2 grid — no empty
slots, unlike the built-in Shortcuts Folder widget on macOS 27.

- **Medium / small** widget, exactly 4 tiles
- Tap a tile → the shortcut runs in the background (Shortcuts app doesn't open)
- Right-click widget → **Edit "Shortcut Pad"** to pick the shortcut for each tile
- Dark theme with dark-green tiles; readable in the unfocused (accented) desktop style

## How it works

```
widget tile ──RunShortcutIntent──▶ widget (sandboxed)
                                    └─ opens shortcutpad://run?name=…
                                         ▼
                              ShortcutPad.app (helper, no UI)
                                    └─ /usr/bin/shortcuts run "<name>"
```

- `RunShortcutIntent` lives in `Shared/` and is compiled into **both** targets:
  the system looks up an interactive widget's intent metadata in the
  containing app, so an extension-only intent is silently dropped.
- The helper writes `shortcuts list` into the widget's container so the edit
  sheet can offer a picker of your real shortcut names.
- When another app is focused, macOS renders the widget in `accented` mode,
  which flattens each layer to one tint and ignores opacity — tiles switch to
  outline-only there.

## Build

Requires Xcode (signed in with an Apple ID; a free Personal Team is enough).

```bash
./build.sh
```

Builds, signs automatically, installs to `/Applications`, and registers the
widget. Then: right-click desktop → **Edit Widgets…** → search "Shortcut Pad".

Apple Silicon only (arm64), macOS 26+.
