# Setups

A setup is a complete desktop: bar, dock, dashboard, widgets, style and wallpaper. Each one is a folder here and is listed in `list.json`.
Everything else (Spotlight, Mission Control, Settings, lock screen, notifications centre, shortcuts) is shared by all setups.

    qs -c nexus ipc call setups list | current | apply <id> | reset
    qs -c nexus ipc call setups toggle                 # all of them as pictures (Super+Shift+W)
    qs -c nexus ipc call setups save <name> | update | rename <id> <name> | remove <id>
    qs -c nexus ipc call setups share <id> <folder> <with wallpaper: true/false> | add <file>

## setup.json

| Key | Meaning |
|---|---|
| `name`, `about` | Shown in Settings > Setups. `preview.webp` next to it is its picture (960 x 540). |
| `style`, `styleOverrides` | Base style (`scripts/colors/styles/<id>.json`) and token overrides on top (`"radius.scale": 1.2`). |
| `config` | Values for the keys listed in `services/Setups.qml` (`configKeys`). |
| `parts` | QML files for panels. `bar`, `dock`, `dashboard`, `notifications`, `osd` and `media` replace the usual panel; other names are additions. `scene` is an `Item` drawn on the wallpaper, under the clock and the widgets; its `clicked(x, y)` is called for a click on the desktop. |
| `faces` | Widget type to `{ "file", "boxes": { "s": [w, h], "m": .., "l": .. } }`. Without `boxes` the usual grid sizes apply. |
| `widgetTypes` | Widgets that only this setup has: `{ "id", "name", "icon", "category", "sizes", "description" }`. Each needs a face. |
| `widgets` | Where they start: `{ "type", "x", "y", "size" }` on a 1920 x 1080 screen, positions on the 88 px grid. |
| `wallpaper` | `{ "file", "sha256" }`: a picture of the [collection](https://github.com/sa-fw-an/nexusos-wallpapers). The installer downloads it, or the desktop when the setup is chosen. |
| `glass` | `true` when the cards are see-through and need the blurred wallpaper behind them. |

## Faces

A face fills the box it gets. It may declare `property string size` ("s", "m", "l"), `property bool live` (false while it is covered, folded or
the screen is off: stop every animation and timer) and `property bool preview`. `enter()` plays its entrance. Dragging, resizing, the menu
and saving belong to `DeskWidget`; a face takes only the clicks of its own buttons.

## Parts

A part's root is a `Scope`, a `PanelWindow` or `Variants`. A replacement answers the same IPC calls and `GlobalStates` flags as the panel it
replaces, so shortcuts keep working. Layer namespaces start with `nexus-setup`; add `blur` to the name for a blurred background.
Colours, radii, fonts and durations come from `Appearance`. Files in a setup refer to each other by relative path.

## The user's own setups

They are in `~/.config/nexusos/setups/my-<name>/`: `setup.json`, `preview.webp` and, if it came with one, `wallpaper.<ext>`.
`setup.json` has `name`, `style`, `styleOverrides`, `config`, `widgets`, `wallpaper` and `base`, the id of the setup it was made from.
All the rest (`parts`, `faces`, `widgetTypes`, `glass` and any key added later) is read from the base, so it is never copied. If the base
is gone, the usual panels and widget styles are used.

A shared setup (`.nexus-setup`) is a zip file with the same files. `scripts/setups/looks.py` writes and reads them and accepts values only:
a new key in `configKeys`, or a new style token, also needs a line with its type and range there.
