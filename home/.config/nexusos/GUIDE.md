# NexusOS user guide

Short answers, grouped by what you want to do. Every shortcut is in the table at the end.
Tip: press **Super+/** to see the shortcuts on screen. In Spotlight, type `what` to see what's new.

---

## Everyday use

### The bar
- **Workspace dots** on the left. A filled dot has windows; an outline dot is empty. Hover a dot for a tooltip.
  Scroll over the dots to switch desktops. Right-click them for Mission Control.
- **The island** sits in the centre. See *Dynamic Island* below.
- **The window title** shows the app's real name, like "Files", not `org.gnome.Nautilus`.
- **Click the clock** to open the Dashboard. Hover it to see the date, uptime, your next events and your top Board tasks.
- **Battery** shows a plug when the charger is in.
- **The heartbeat cookie** beats when someone uses SSH or Remote Desktop. It turns grey if the remote access drops.
- Hover popups close by themselves when another panel opens.

### Dashboard
Open it by clicking the clock, or with **Super+A** or **Super+N**. It opens on the screen you are using.
- **Tabs:** Overview, Media, Pins, Board, Wallpapers and Weather. Press **1–6** to jump to a tab, **Ctrl+Tab** to go to the next one, and **Esc** to close.
- **Overview:** the clock, calendar, sliders, Wi-Fi and Bluetooth tiles, notifications and the power row.
  The power row warns you before it cuts off people connected over SSH or Remote Desktop.
- **Your events:** Settings > Calendars adds Google Calendar, Outlook, iCloud and others by their calendar link, or an .ics file. Days with events have dots; click a day to see them. Events are only shown, never changed.
- **Board:** add a card and press Enter. Right-click a card to edit, move or delete it.
  **Ctrl+←/→** moves the selected card to another column.
- **Media:** player controls and one list of outputs. With nothing playing, buttons start your music app.
- **Wallpapers:** opens in the current wallpaper's folder. Use the folder chips at the top to move around.
- The bar's clock and battery stay visible while the Dashboard is open.

### Dynamic Island
- While music plays, a media pill shows in the bar's centre. Click it for the media card, which has the art, controls and an output picker.
- Short events show as capsules under the bar: volume, brightness, charging, downloads, remote logins, fingerprint, notifications and timers.
  Each kind of event has its own shape. Capsules go away on their own.

### Notifications
- Notifications from one app are grouped together, shown as "+N more". Click the chevron to read the full text.
- Right-click a notification for more options. The action buttons fill the row.
- While the Dashboard is open, new notifications don't pop up; they wait in the Dashboard list.
- **Focus mode** (**Super+F12**) turns on Do Not Disturb. Your old setting comes back when you leave.

### Spotlight
Open it with **Super+Space**. Tap **Super** alone for all apps; **Super+V** opens clipboard history.
- Just type. Results mix apps, commands, files, windows and calculations. Small typos are forgiven.
- **Prefixes** switch the mode:

| Type | Mode |
|---|---|
| `=` | Calculator, units, time zones |
| `:` | Emoji and symbols |
| `cb ` | Clipboard history |
| `f ` | Files |
| `w ` | Open windows |
| `tr ` | Translate (`tr :de hello` translates into German) |
| `svc ` | System services: status and logs |
| `>` | Commands, including your own scripts |

- **Ctrl+1–8** jumps between modes: Home, All apps, Commands, Files, Clipboard, Emoji, Windows, Services. It works on any keyboard layout.
  You can also click the rail on the left.
- **Ctrl+K** opens the actions for the selected result, for example *Reveal in Files*, *Copy path*, *Paste*, *Close window* or *View logs*.
  The hint chips at the bottom show each action's shortcut.
- **Clipboard:** Enter pastes into the app you were using. Ctrl+Enter copies only. Ctrl+P pins an entry, and Del removes it.
- **Your own commands:** put executable scripts in `~/.config/nexusos/commands/`.
  Spotlight shows them under Commands. Ctrl+Shift+P pins a command to Home.
- Backspace in an empty box goes back to Home. Esc closes.

**Snippets:** in the clipboard list, Ctrl+S saves an entry under a name you type. Snippets are listed there, and typing the start of a name in Spotlight finds them; Enter pastes. Ctrl+R renames, Del deletes, Ctrl+E opens the file (`~/.local/share/nexus/snippets.md`: a `## name` line, then the text). Nothing watches what you type.

### Mission Control
Open it with **Super+Tab** or a four-finger swipe up. The desktop strip runs along the top.
- **Move a window:** drag it onto a desktop in the strip. Drop it on **+** to make a new desktop, or on another screen's tile to send it there.
- **Type to search:** start typing and Spotlight's window search takes over.
- **Keyboard:**
  - arrows or Tab pick a window, and Enter opens it;
  - **Ctrl+1–9** sends the window to that desktop, and **Ctrl+0** to a new one;
  - **Shift+←/→** moves it one desktop, and **Shift+↑/↓** moves it to another screen;
  - Del closes the window, and **Ctrl+A** shows the windows of every screen.
- **Alt+Tab** switches windows, also those on other desktops and screens, while you hold Alt. Alt+Shift+Tab goes back, and Esc cancels.
- **Alt+`** (the key above Tab) switches between the windows of the app you are using, on every desktop.
- **Super+Shift+Tab** opens the workspace grid.

### Snap (Windows 11 style)
- **Drag a window** by its title bar to a screen edge. The left or right edge gives half the screen, a corner gives a quarter, and the top edge maximizes.
- **Drag to the top centre** to show the layout picker. Drop the window on a zone.
- **Snap Assist:** once one half is filled, your other windows are offered for the free space. Pick one with the arrows and Enter, or with a click.
- **Keyboard:** **Super+←/→/↑/↓** snaps like on Windows. **Super+Z** opens the layout picker:
  numbers choose a layout, arrows choose a zone, and Enter applies it.
- Drag a snapped window away and it gets its old size back.
- **Resize a snapped window** at the edge it shares with another one, and both change together.
- **Right-click a title bar**, or press **Alt+Space**, for the window menu: minimize, maximize, snap, move to another desktop, close.

### Desktop widgets
- **Add widgets:** right-click the desktop and choose **Widgets…** to open the Widget Store.
  - Type to search.
  - Drag a card onto the desktop, or press Enter to add it.
  - Choose the Cookie or Ink look at the top.
  - Esc clears the search, then closes the store.
- **Move a widget:** drag it. Widgets never overlap. A click does nothing else, so you can't move one by accident.
- **Right-click a widget** for its menu, which has *Widget Settings…*.
- Widgets are hidden on Remote Desktop screens. To show them there, set `background.remoteWidgets: true`.

### Windows
- **Title bar buttons:** minimize, maximize and close on the right. GTK apps such as Files now have the same three buttons.
- **Minimize** (**Super+H**) moves the window to a hidden desktop. **Super+Shift+H** shows your minimized windows.
- **Cascading:** each new window opens 32 px down and right of the last one, so it never covers it completely. The first window on a desktop opens in the centre.
- Focusing a window also brings it to the front.

- **Reopen windows after a restart** (off by default): turn it on in **Settings › Multitasking**.
  Your apps open again on the same desktops, in the same places. Terminals and games stay closed.
  What was open inside an app comes back only if the app remembers it.

### Files
- **Quick look:** select a file in Files and press **Space**. Arrow keys show the next file; Space or Esc closes it.
- **Previous versions:** right-click a file or folder and choose **Previous versions**. *Open* shows an old version read-only.
  *Restore a copy* puts it next to the original with its date in the name; the present file is never replaced.
  - Looking for a deleted file? Right-click the folder it was in.
  - This needs a btrfs home folder and `snapper` with a config for it; how often it saves is set there.
  - The copies are on the same disk, so they are not a backup.
- **Send to a nearby device:** right-click files and choose it, or open **LocalSend** from Spotlight or **Settings › Sharing**.
  The other phone or computer needs LocalSend and the same network.
  This computer can receive only while the LocalSend window is open.
- **Files and links without a program:** a double click tells you what the file is and offers one free program, with its size. Nothing is installed until you say so.
  All offers are listed in **Settings › Apps**, for example Word, Excel and PowerPoint files. A mail address asks once where you write your mail.
- **Calendar invitations** show what, when (in your time) and where. Take the reminder, or add the event in your calendar app or browser: a calendar added in Settings > Calendars then shows it here too.
- **Printing:** **Settings › Printers** installs it in one step, finds printers in your network and at USB, and shows what waits or why it stopped. A plain text file sent with `lp` from a terminal can fail: the print filter of CUPS (libcupsfilters 2.2.1) crashes on the Nimbus fonts. Print it from an app instead.

---

## Settings highlights (Super+I)
- **Search:** the search box finds single settings, not only pages. Try "caps", "proxy" or "cursor size".
  Clicking a result opens the page and highlights that setting.
- **Accessibility:**
  - **Reduce motion** removes movement in the shell, windows and apps. Short fades stay.
  - **Large text** makes text in apps and in the shell 25% bigger.
  - **Screen reader support** lets Orca and other tools read apps. Apps opened after the change follow it at once; all apps follow it after the next sign-in. You need to install Orca yourself.
  - **High contrast**, **Cursor size** and **Zoom** (also Super+= and Super+-) are on the same page.
- **Typography & motion:**
  - **Animation speed** sets the speed for the shell and for window animations together.
  - **Fonts:** choose the Interface, Titles, Numbers and Monospace fonts from a searchable list of installed fonts.
- **Power › Lighter effects on battery:** on battery or in Power Saver, blur, shadows and animations turn off. They come back on the charger.
- **Notifications › Notifications on the lock screen:** the lock screen shows how many notifications are waiting, never what they say.
- **Shortcuts:** change key bindings here. The changes apply at once, with no reload.
- **Sharing:** turn SSH and Remote Desktop on or off, and set the Remote Desktop password.

---

## Remote use

### SSH
- **Settings › Sharing** turns the SSH server on or off; it asks you to confirm before it turns it off.
- **Terminals that survive a dropped connection:** `ssh -t user@host .local/bin/nexus-keep`; run it again to come back. Settings > Sharing > Keep terminals running does it for every login (off by default). Ctrl+B, then D leaves it running; `exit` ends it. Logins share one session; `nexus-keep NAME` opens another. For one plain login while it is on, name the shell: `ssh -t user@host bash`. `ssh host command`, scp and sftp never use it. Undo by hand: `nexus-keep --off`. A restart of the computer ends the sessions.

### Remote Desktop (RDP)
The server (`nexus-rdp`, source in `src/nexus-rdp`) is not part of the installer. Once you have built and installed it:
1. Turn it on in **Settings › Sharing › Remote desktop** and set a password.
   Use a different password from your login password.
2. On your own network, connect Remote Desktop Connection (`mstsc`) or FreeRDP to the computer's address on port 3389.
   Do not open that port to the internet; use a VPN or a tunnel to reach it from elsewhere.

Good to know:
- **Wait 2 minutes after the computer starts.** It refuses new screens until it has been up for 2 minutes and is not busy.
  It also waits 60 s between adding and removing screens. mstsc retries by itself, so just let it reconnect.
- **If you drop off, your session is kept for 15 minutes.** Reconnect and you land where you left off.
- **Stuck keys release themselves.** Held keys and modifiers reset on every reconnect, focus change and disconnect.
  If Ctrl or Super ever seems stuck, click outside the mstsc window and back in.
- Ctrl+Alt+F-keys are blocked, so they can't switch the computer's console.
- With the lid closed, a laptop's own screen stays off while you are connected.

---

## Recovery

### What happens on its own
- **A shell part crashes:** `nexus-qs-keeper` restarts Spotlight or Mission Control within about 7 s.
  `nexus-qs-watchdog` restarts the main shell within about 10 s if it is gone, or if it hangs.
- **The shell uses a lot of memory:** when it stays more than 300 MB above its level after login for 20 minutes, you get one notice a day suggesting a restart.
- **A settings file is damaged or suddenly almost empty:** the missing values come back from the last good copy, the
  damaged file stays next to it as `config.json.broken-DATE`, and a message says so. A key or two that you take out by
  hand simply goes back to its default. Deleting `config.json` alone brings your settings back too. To start fresh with all
  defaults, run `nexus-config-set --reset`: it first keeps your settings as `config.json.bak-reset-DATE`.
  `nexus-config-set --restore FILE` puts such a copy, or one of the good copies, back (yours is kept the same way).
  If the settings and the last good copy were both emptied, a message says so and its button does this for you.
- **You emptied your notes, tasks or pins and want them back:** older copies are in `~/.local/state/nexus/good`, for
  example `local_share_nexus_notes.md.day-20260115` (the last 3 days with a change) and `....before-20260115-093000`
  (before a large part was removed, the last 3). `.clash-DATE` is the side that lost when the shell and
  another program changed the file in the same moment (the last 3).

### What you can do
- **Ctrl+Super+R** restarts only the shell parts that died. If all of them are running, it restarts them all.
- **Look at the logs:**
  - `~/.cache/nexus/qs-exit.log` has one line per shell exit, with its exit code;
  - `~/.cache/nexus/qs-nexus.log` has the shell's output;
  - `~/.cache/nexus/qs-keeper.log` and `qs-watchdog.log` show the restarts.
- **Find missing parts:** `./install.sh doctor` in the folder you cloned.
- **Remove an extra** (Arch):
  - Quick look: `sudo pacman -Rns sushi`
  - The right-click entries in Files: `sudo pacman -Rns nautilus-python`

---

## Keyboard shortcuts

| Keys | What it does |
|---|---|
| **Search and shell** | |
| Super+Space | Spotlight |
| Super (tap) | All apps |
| Super+V | Clipboard history |
| Super+Shift+V | Paste as plain text (in the clipboard list: Shift+Enter) |
| Super+A / Super+N | Dashboard |
| Super+/ | Keyboard shortcuts on screen |
| Super+I | Settings |
| Super+F12 | Focus mode |
| Super+M | Media controls |
| Super+K | On-screen keyboard |
| Super+J | Show or hide the bar |
| Super+Shift+W | Switch the desktop setup |
| Ctrl+Super+T | Change wallpaper |
| Ctrl+Super+Alt+T | Random wallpaper |
| Ctrl+Super+Shift+D | Light or dark mode |
| Ctrl+Super+R | Restart shell parts |
| Ctrl+Super+Alt+/ | Edit your own key bindings |
| **Windows** | |
| Super+Tab | Mission Control |
| Super+D or Super+Alt+D | Show the desktop; again brings the windows back |
| Super+Shift+Tab | Workspace grid |
| Alt+Tab / Alt+Shift+Tab | Switch windows |
| Alt+` / Alt+Shift+` | Switch windows of the same app |
| Alt+Space or right-click the title bar | Window menu |
| Super+←/→/↑/↓ | Snap the window |
| Super+Z | Snap layouts |
| Super+Alt+arrows | Focus the window in that direction |
| Super+Shift+arrows | Move the window in that direction |
| Super+Q | Close the window |
| Super+Shift+Alt+Q | Force-close a window |
| Super+H | Minimize |
| Super+Shift+H | Show minimized windows |
| Super+↑ or double-click the title bar | Maximize |
| Super+F | Fullscreen |
| Super+Alt+Space | Float or tile |
| Super+Alt+P | Pin the window on all desktops |
| Super+drag / Super+right-drag | Move / resize a window |
| **Desktops** | |
| Super+1…0 | Bring that desktop to this screen |
| Super+Alt+1…0 | Send the window to that desktop |
| Super+scroll, Ctrl+Super+[ / ] | Previous or next desktop |
| Super+Shift+Page Up/Down | Send the window to the previous or next desktop |
| Super+S | Scratchpad |
| Super+Alt+S | Send the window to the scratchpad |
| Super+P | Project: laptop only, duplicate, extend or second screen |
| **Screenshots and tools** | |
| Print | Screenshot, saved to Pictures/Screenshots and copied |
| Ctrl+Print | Screenshot to the clipboard only |
| Alt+Print | Screenshot of the window, with its title bar |
| Super+Shift+5 | Screenshot and recording toolbar, with a timer |
| Super+Shift+S | Screenshot a region |
| Super+Shift+X | Copy text from the screen |
| Super+Shift+T | Translate text on the screen |
| Super+Shift+A | Search a region with Google Lens |
| Super+Shift+C | Pick a colour |
| Super+Shift+R | Record a region |
| Super+Shift+Alt+R | Record the screen with sound |
| Super+= / Super+- | Zoom in or out |
| **Apps** | |
| Super+Return, Super+T, Ctrl+Alt+T | Terminal (Ctrl+Shift+F searches it; closing asks while a command runs) |
| Super+E | Files (pictures open in Image Viewer, PDFs in Document Viewer) |
| Super+W | Browser |
| Super+C | Code editor |
| Super+X | Text editor |
| Ctrl+Super+V | Volume mixer |
| Ctrl+Shift+Esc | Task manager |
| **Media** | |
| Super+Shift+P | Play or pause |
| Super+Shift+N / Super+Shift+B | Next or previous track |
| Super+Shift+M | Mute |
| Super+Alt+M | Mute the microphone |
| **Session** | |
| Super+L or Super+Shift+L | Lock |
| Ctrl+Alt+Delete | Power menu |
| Ctrl+Shift+Alt+Super+Delete | Shut down |
| Super+Alt+F1 | Pass all keys to a virtual machine (press again to leave) |

If sleep is turned off on your system (masked in systemd), Sleep in the power menu is off too.
