# What's new in NexusOS

The newest changes first, then a quick tour of the main features. Open this any time from Spotlight: type **what's new**.
Settings live in **Settings** (Spotlight: type the page name) or, where noted, in `~/.config/nexusos/config.json`.

## New in 1.0.5 (31 December 2026)

- **Languages**: all of them are there, English (India) too. **Settings › Region & language**: type a language or a country. The region for dates, numbers and currency can differ from the language.
- **Second screen**: drag a window over in Mission Control and you see it travel there.
- **Seconds** in the bar and the desktop clocks: **Settings › Date & time › Show seconds**.
- **Wi-Fi** tells you when there is no internet, and **Saved networks** has a switch for connecting automatically.
- **Caps Lock, Num Lock, volume and brightness** answer every press.
- **Charger**: the sound comes the moment you plug it in or pull it out.
- **Hide apps** you never open: right-click one on the app screen and choose **Hide**. Its whole name typed in Spotlight still finds it, and **Hidden apps** in **Settings › Apps** shows it again.
- **The app screen** says what was done and what went wrong.
- **Hidden docks** in Glass Island, Night Glass and Terminal come out at the screen edge and stay while the pointer is on them.
- **Your own shortcuts**: a mistake in your file no longer brings old shortcuts back.
- **Cloudflare WARP**: its switch stays where you put it while it connects.
- **Settings** is easier to read with a glass look: nothing shines through the heading at the top of a page any more.

## New in 1.0.4 (31 December 2026)

- **Windows** remember better: full screen, minimise and restore bring tiles, columns and dialogs back to their old place. Close a dialog and you type in its own window again.
- **Volume keys** keep the balance between left and right (**Settings › Sound**).
- **Board**: Tab goes from field to field, also out of the notes.
- **Wallpapers**: AVIF and very large pictures work. A damaged file is refused, and your old wallpaper stays.
- **Light or dark**: what you choose by hand holds until the schedule changes it next, also after a restart of the desktop.
- **Remote desktop**: newer programs can connect, and copying many files at once loses none.
- **Memory and battery**: panels that are closed do no more work, and changing setups leaves nothing behind.
- More than 300 repairs in windows, setups, music, calendar, notifications, wallpapers and languages.

## New in 1.0.3 (31 December 2026)

- **Top bar**: only the desktops in the middle. Network, Bluetooth, battery, date and time are at the right, and everything else shows only when it matters.
- **Dashboard**: opens in the corner under the clock, always at the same place. Dark mode, screenshot and waiting updates are in it now, not in the bar. **Settings › Top bar › Buttons** brings the buttons back.
- **New Dashboard pages**: *Clipboard*, with everything you copied, and *System*, with load, heat, remote access, services and the programs that use the most. **Dashboard pages** in **Settings › Top bar** chooses which pages are in the list; Pins, Board and Weather are off at first.
- **Reopen windows after a restart** also brings back full screen, minimised windows and the normal size of maximised ones. A terminal that opens by itself goes back to its place. The switch is in **Settings › Multitasking**.
- **Memory**: closing windows while the lid is closed no longer holds graphics memory, and panels, pictures and scans rest when nobody looks.
- **Clipboard** (Super+V): the list is there at once, long texts can be copied too.
- More than 700 repairs: Settings, bars at every side, setups, Dock, chat, search, drives and the installers.

## New in 1.0.2 (30 December 2026)

- **Title bars**: one per window, the same everywhere an app allows it, also in apps you install later. Rest the pointer on a button to see what it does and its shortcut. While a window is maximised, the button shows that it restores.
- **Typing** right after Alt+Tab, or into the search of Mission Control, no longer loses letters.
- **Windows**: the line around them is a little wider, so you see at once which one is active. Maximised windows reach right into the corners of the screen.
- **Remote desktop**: the wallpaper follows the size of the remote window, shaking the pointer works there, and the camera of the other computer can be used here.
- **Search**: sums like `2(3+4)` and `log(8,2)`, and units like `5 lbs to kg`.
- **Chat**: models on this computer can ask to run a command too; you approve each one.
- More than 180 repairs in Settings, bar, Dock, notifications, wallpaper, widgets, calendars, commands and the installers.

## New in 1.0.1 (30 December 2026)

- **Previous wallpaper**: right-click the desktop to take back the last change, up to 20 times.
- **Overlay**: pull a corner to change the size of a panel. Screenshots from there no longer show the overlay.
- **On-screen keyboard**: stands above the Dock, and Caps leaves the shortcuts of the real keyboard alone.
- **Bar**: its buttons act when you let go, so you can change your mind.
- **Typing**: an app that jumps to the front no longer takes the rest of your word, and after Alt+Tab your letters go to the new window.
- **Windows** stay on the screen when its scale, resolution or rotation changes.
- **Reminders**: "2 pills in 2 hours" rings in two hours. Where a time is not clear, it asks.
- **Calculator**: megabits and megabytes, more currency signs, and right results with a decimal comma.
- **Terminal editor**: says which text is not saved before it closes.
- **Safer**: the touchpad driver is built from a checked source only, and new remote desktop passwords have at least 8 characters.

## New in 1.0.0 (30 December 2026)

- **Safer**: names, titles and links from outside cannot start commands. The AI chat asks before it changes a setting, and runs exactly the command it showed.
- **Private**: *AI features* on *Off* or *Local only* stops every request to online AI services, also for wallpapers.
- **A way back**: `./install.sh back` returns to the version before the last update. `./install.sh report` writes a file for a bug report, without personal data.
- **Repairs itself**: a damaged file with settings, setups, reminders or shortcuts is replaced by its last good copy.
- **Easier to use**: buttons and switches answer Tab, Space and Enter, text is easier to read, and Reduce motion also stops the waves.
- **Colours**: GTK 3 apps follow light, dark and new colours while they are open.
- **Dashboard**: opens a little sooner and shows the network speed at once.

## Added in December

- **Nine setups**: Super + Shift + W changes the whole desktop. Save your own and share it as a file.
- **Tiling**: Super + Y lets windows share the screen, Super + Shift + Y goes through four styles.
- **Guide book**: Super + H, with a search box.
- **Calendars**: Google, Outlook, iCloud and others in the Dashboard, the clock and the widgets (**Settings → Calendars**).
- **Screen time**: how long you used each app, kept on this computer only (**Settings → Screen time**).
- **Find the pointer**: shake it and it grows for a moment.

## Shortcuts at a glance

| Keys | What it does |
|---|---|
| **Super + H** | Guide book: what everything does, and every shortcut |
| **Super + Space** | Spotlight: apps, commands, files, clipboard, emoji, windows, services, maths |
| **Super + V** | Clipboard history (Spotlight's clipboard view) |
| **Super + P** | Display modes: laptop only, duplicate, extend, second screen only |
| **Super + F12** | Focus mode on / off |
| **Super + Tab** | Mission Control (also a 4-finger swipe up) |
| **Alt + Tab** | Window switcher (keep Alt held, release to switch) |
| **Click the bar clock** | Dashboard |
| **Right-click the desktop** | Desktop menu, including the Widget Store |

## Spotlight (Super + Space)

- **Home**: the empty view shows your frequent apps, pinned providers, and recent items. The rail on the left switches providers with the mouse.
- **Prefixes** (type them first):
  - `cb ` clipboard
  - `:` emoji
  - `w ` open windows
  - `tr ` translate
  - `=` calculator (plain sums like `12*7`, `now to tokyo` and `$20 to eur` work without it)
  - `f ` files
  - `svc ` services (read-only status; logs open in kitty)
  - `>` commands
- **Ctrl + K** opens the action panel for the selected item. Backspace on an empty search goes back.
- **Your own commands**: drop an executable script in `~/.config/nexusos/commands/` with `# @title`, `# @icon` and `# @mode` (output, silent, terminal or markdown) in its header. See the README there.
- Risky system commands (Restart Wi-Fi, Remote Desktop) ask before running.

## Clipboard (Super + V)

- Enter pastes into the window you were in; Ctrl + Enter only copies.
- **Pin** entries to keep them at the top. Delete removes an entry.

## Mission Control (Super + Tab)

- **Strip on top**: one live thumbnail per desktop. The desktop you're on has a filled cookie with its number. The label is the desktop's custom name, otherwise the app that's focused there. **+** adds a desktop, and hovering a desktop shows ✕ to close it.
- **Drag a window** onto a desktop (or onto **+**) to move it there without following it.
- **Drag a desktop** onto another to swap their windows. If you were on one of them, you stay with your windows.
- **Keyboard**:
  - arrows select
  - Enter opens
  - **Ctrl + 1…9** moves the selected window to that desktop
  - **Del** closes it
  - **Ctrl + A** toggles **all screens**
  - any letter searches the open windows
  - Esc goes back
- **Per screen**: it opens on the screen you're on and shows only that screen. The screen chip at the top right (or **Ctrl + A**) shows every screen. Your choice is remembered.

## Dashboard (click the bar clock)

The clock, calendar, media, quick toggles (Wi-Fi, Bluetooth, Night light, Awake), sliders, weather, system load, notifications and power buttons, in one panel.

## Desktop widgets

- **Right-click the desktop → Widgets…** opens the **Widget Store**, a sheet with live previews. Drag a card onto the desktop, or press Add.
- **Right-click a widget** for its menu:
  - skin: **Flat**, **Ink** or **Cookie**
  - size: **Small**, **Medium** or **Large**
  - **Widgets…**
  - **Widget Settings…**
  - **Remove**
- Drag a widget to move it. Widgets snap to a 16 px margin from the edges.
- Turn widgets off or tune them: **Settings → Desktop**.

## Focus mode (Super + F12)

Everything except the focused window dims, desktop widgets fold into small cookies at the edge, notifications go quiet (*Do not disturb*) and the island shows a pomodoro ring.

To change it, edit `focusMode` in `config.json`:

- `dim` sets how dark the rest of the screen gets
- `dnd: false` lets notifications through (also a switch in **Settings → Notifications**)
- `pomodoro: false` turns off the timer

## Night server mode

When the lid is closed and nobody has touched anything for 5 minutes, or between 01:00 and sunrise after 10 idle minutes, the desktop becomes a calm server scene. It shows a big clock, host, uptime and temperature, health cookies for SSH and Remote Desktop, and the last logins.

Any input, sunrise, opening the lid or locking ends it.

It is off in a new installation. **Turn it on or off**: *Quiet scene when nobody is there* in **Settings → Desktop**. Change the lid delay with `nightServer.lidIdleSeconds`.

## Lock screen

- **Chips** under the clock: weather, battery, the number of notifications, and who is connected (Remote Desktop / SSH).
- Notification text stays hidden unless you allow it.
- Each chip has a switch in **Settings → Screen lock & privacy**. The ones for notifications, and for their text (the latest 3), are in **Settings → Notifications**.
- **Hint**: after 5 seconds without typing, a hint appears: "Touch the sensor or type your password" (or "Type your password" without fingerprint).

## The heartbeat cookie

A small cookie in the bar shows the server's health at a glance: SSH, Remote Desktop and, if you use one, a Cloudflare tunnel.

- **Calm "good" shape, bar colour**: everything is up.
- **Red "alert" shape**: one of them is down.
- **One soft beat**: something just happened (a login, a connection, a tunnel change).

## Shapes have meanings

The same shapes mean the same thing everywhere: island, widgets, lock screen.

| Shape | Means |
|---|---|
| **Sunny** | all good |
| **Clover** | a notification |
| **Puffy** | busy / working |
| **Pill** | progress |
| **9-sided cookie** | charging |

The cookie with a number in Mission Control's strip marks the desktop you're on.

## Notifications

- **Glance first**: an ordinary notification shows as a short capsule on the **Dynamic Island**, with no popup.
- A full **popup card** under the bar (on the screen you're on) appears only when the notification:
  - has buttons (Reply, Archive…)
  - has an image
  - is urgent
  - reports progress (downloads)
- **Cards**:
  - app icon in a cookie, with buttons as pills
  - swipe left or right (or middle-click) to dismiss
  - hovering pauses the timeout
  - urgent ones are tinted and stay until you dismiss them
- **Stacking**: cards group by app, newest on top, with **+N more** to expand a group. At most 3 groups show, then a **+N** chip.
- **Quiet**: nothing pops up while the screen is locked, in *Do not disturb* or in Focus mode.
- To silence an app, or for *Do not disturb*: **Settings → Notifications** (muted apps go to the list only).
- To clear everything: the Dashboard's clear button, or `qs -c nexus ipc call notifications clear`.

## Theme presets

**Settings → Theme & colours** picks where colours come from:

- the **wallpaper** (automatic)
- a **custom accent**
- a **preset**: NexusOS, Catppuccin, Dracula, Rosé Pine, Nord, Gruvbox, Tokyo Night, Everforest, or **Ink** (monochrome, ink on paper)

Light and dark can follow a schedule. The shell, GTK and Qt apps, kitty and Hyprland recolour together with a circle-wipe reveal.

## Updates

**Settings → Updates** shows whether updates are available (checked without root) and has an **Update now** button.

It runs `nexus-update`, which asks for your password in a window; with AUR packages it opens a terminal. Nothing updates on its own.

## Terminal greeting

Type `fastfetch` in a terminal: it shows the NexusOS pixel cookie and three boxes (System, Desktop, Hardware) in your theme colours.

To regenerate the logo, run `~/.config/fastfetch/nexus-pixel.py`.

## If something looks wrong

See *Updates and recovery* in the guide book (**Super + H**): restarting the shell parts, and where the logs are.
