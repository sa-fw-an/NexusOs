# Setups

A setup is a complete desktop: bar, dock, dashboard, widgets, style and wallpaper. Each one is a folder here and is listed in `list.json`.
Everything else (Spotlight, Mission Control, Settings, notifications centre, shortcuts) is shared by all setups.

    qs -c nexus ipc call setups list | current | apply <id> | reset
    qs -c nexus ipc call setups toggle                 # all of them as pictures (Super+Shift+W)
    qs -c nexus ipc call setups save <name> | update | rename <id> <name> | remove <id>
    qs -c nexus ipc call setups share <id> <folder> <with wallpaper: true/false> | add <file>

## setup.json

| Key | Meaning |
|---|---|
| `name`, `about` | Shown in Settings › Theme & colours. `preview.webp` next to it is its picture (960 x 540). |
| `style`, `styleOverrides` | Base style (`scripts/colors/styles/<id>.json`) and token overrides on top (`"radius.scale": 1.2`). |
| `config` | Values for the keys listed in `services/Setups.qml` (`configKeys`). |
| `parts` | QML files for panels. `bar`, `dock`, `dashboard`, `notifications`, `osd` and `media` replace the usual panel; other names are additions. `scene` is an `Item` drawn on the wallpaper, under the clock and the widgets; its `clicked(x, y)` is called for a click on the desktop. |
| `barPlaces` | Edges where its `bar` can be: `"top"`, `"bottom"`, `"left"`, `"right"`, the usual one first. Without it, all four. Settings offers only these. |
| `lock` | QML file for the look of the lock screen, see below. Without it the usual one is shown. |
| `faces` | Widget type to `{ "file", "boxes": { "s": [w, h], "m": .., "l": .. } }`. Without `boxes` the usual grid sizes apply. |
| `widgetTypes` | Widgets that only this setup has: `{ "id", "name", "icon", "category", "sizes", "description" }`. Each needs a face. |
| `widgets` | Where they start: `{ "type", "x", "y", "size" }` on a 1920 x 1080 screen, positions on the 88 px grid. |
| `wallpaper` | `{ "file", "sha256" }`: a picture of the [collection](https://github.com/sa-fw-an/nexusos-wallpapers). The installer downloads it, or the desktop when the setup is chosen. |
| `glass` | `true` when the cards are see-through and need the blurred wallpaper behind them. |

## Shared parts

`shared/` holds what several setups use; import it as `"../shared"`. A setup adds the look. `DockApps` is the list of apps with everything a dock does with
them; `DockWindow`, `DockSlot`, `DockTip` and `DockCalls` make the dock around it. `Playing` is the player, `Sky` the weather, `Controls` the switches.
`Screens.withBar` (`services/core`) are the screens that get a bar.

## Faces

A face fills the box it gets. It may declare `property string size` ("s", "m", "l"), `property bool live` (false while it is covered, folded or
the screen is off: stop every animation and timer) and `property bool preview`. `enter()` plays its entrance. Dragging, resizing, the menu
and saving belong to `DeskWidget`; a face takes only the clicks of its own buttons.

## Parts

A part's root is a `Scope`, a `PanelWindow` or `Variants`. A replacement answers the same IPC calls and `GlobalStates` flags as the panel it
replaces, so shortcuts keep working. Layer namespaces start with `nexus-setup`. If the name ends in `-blur`, Hyprland
blurs what is behind it wherever the layer is at least half opaque (`hypr/custom/rules.lua`). That is drawn again with every change behind the layer,
so it is only for glass that lies over windows; a card on the desktop draws the blurred wallpaper itself.
Colours, radii, fonts and durations come from `Appearance`. Files in a setup refer to each other by relative path.

## The user's own setups

They are in `~/.config/nexusos/setups/my-<name>/`: `setup.json`, `preview.webp` and, if it came with one, `wallpaper.<ext>`.
`setup.json` has `name`, `style`, `styleOverrides`, `config`, `widgets`, `wallpaper` and `base`, the id of the setup it was made from.
All the rest (`parts`, `barPlaces`, `faces`, `widgetTypes`, `glass` and any key added later) is read from the base, so it is never copied. If the base
is gone, the usual panels and widget styles are used.

A mix also has `mix`: the setup each place comes from (`bar`, `dashboard`, `dock`, `desktop`, `lock`, `style`). `services/setups/Mix.js` makes a setup of it;
a bar that also draws the panels (`osd` in its `parts`) brings its own Dashboard. So a part never takes for granted that the rest of its setup is there.

    qs -c nexus ipc call setups mix | take <place> <id> | dropMix

A shared setup (`.nexus-setup`) is a zip file with the same files. `scripts/setups/looks.py` writes and reads them and accepts values only:
a new key in `configKeys`, or a new style token, also needs a line with its type and range there.

## Lock screen

`lock` is a face drawn over the shared lock surface (`modules/ii/lock/LockSurface.qml`). It only draws. The password field, the keys, the check of
the password, the fingerprint reader, the session lock, suspend and the power menu stay in the shared code. The field is always there and has the
keyboard, hidden under the face; a face shows how many characters are typed, never which.

    import QtQuick
    import qs.modules.ii.lock

    Item {
        id: root
        required property LockState lock          // what to show, documented in modules/ii/lock/LockState.qml
        readonly property Item field: pill        // where the password is shown
        readonly property Item clock: time
        readonly property Item power: powerButton // the power menu opens above it, so keep it in the lower half
        readonly property bool followsSong: true  // only with a progress bar: keeps lock.songPosition moving
        ...
    }

| In `lock` | |
|---|---|
| `time`, `figures`, `half`, `now`, `user` | "9:26 AM", "09:26" (always the digits 0-9), "AM", the date, the user's name. |
| `length`, `busy`, `wrong`, `lockedOut` | Characters typed; being checked; refused; too many tries. |
| `prompt`, `message`, `alarm` | The text for the empty field; only what just happened (also Caps Lock); whether that is bad news. |
| `finger` | `""` (no reader), `idle`, `scanning`, `failed`, `success`, `lockedOut`. |
| `capsLock`, `layout`, `battery`, `weather`, `media`, `notifications`, `notices`, `remote` | As the settings allow. `battery`, `weather` and `media` are `null` when there is nothing to show, `notifications` is -1 when they are hidden, `notices` is empty unless their content may be shown. Show `remote` (somebody is connected from outside) on every screen. |
| `here`, `resting`, `still` | This screen has the password field (the others show the clock and `remote`); nobody is there, the field may hide; stop every endless animation. |
| `enter`, `leave`, `rise(k)`, `fall(k)`, `leaving` | How far the lock screen has come or gone, 0 to 1, whole and for the k-th element (0 to 4). Bind to them instead of starting animations. |
| `submit()`, `openPower()`, `previousSong()`, `toggleSong()`, `nextSong()` | For the face's buttons. |
| signals `refused`, `fingerRefused` | Shake. |

A face that does not load, is no `Item` with these properties, needs more than 0.7 s or shows neither its field nor its clock is taken away and
the usual lock screen appears; the reason is in the log. It is chosen when the screen is locked, a setup that is applied meanwhile brings its
own the next time. `LockDots` draws one mark for each character. Look at every state without locking:

    qs -c nexus ipc call lock preview on
    qs -c nexus ipc call lock previewState idle | awake | typing | busy | fail | fingerfail | fingerretry | success | lockout | armed | caps | all
