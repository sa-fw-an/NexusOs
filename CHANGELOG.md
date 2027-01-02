# Changes

`./install.sh update` installs the newest version, `./install.sh back` returns to the one before.

## Unreleased

- A display connected shortly after a Remote Desktop session sits right beside your screen. The pointer had to cross an invisible screen in between

## 1.4.0 (1 January 2027)

**New**
- **Install apps with pictures:** a window with descriptions, sizes, groups and search, instead of the list in the terminal
- **AppImages become real apps:** a double click adds them with icon and menu entry, and Settings › Apps updates or removes them
- **Updates tell you more:** news from Arch Linux before you update, settings files that an update left beside yours with a comparison, and the services that wait for a restart
- **Repairs in Settings › Updates:** after an installation that was cut off, for damaged programs, slow download servers and signing keys
- **Windows keep the size you gave them:** make one bigger or smaller, close it, and it opens like that the next time, also after a restart
- **Games get their own desktop:** a game that covers the screen becomes full screen on a desktop with its name. Its launcher stays where it is
- **The terminal says when a long command is done:** after more than 10 seconds, and only when you are looking at something else

## 1.3.1 (1 January 2027)

**Repaired**
- **Cooler and quieter with the screen off:** the Performance power mode kept the processor at full clock with nothing to do. It now rests a minute after the screen goes off, and comes back with it. A mode you choose yourself stays
- Local time when you travel: when a second journey starts while the first question is still open, only the newer question stays

## 1.3.0 (1 January 2027)

**New**
- **Local time when you travel:** after you join a network in another time zone, NexusOS offers to change the clock. Off until you turn it on (Settings › Date & time)
- The installer says which step it is at, and how long a part has been running

**Repaired**
- The blinking cursor in the terminal no longer makes the screen redraw all the time, which used power. It now blinks without fading
- A second display that stays black after it is connected is tried again until it shows a picture

## 1.2.0 (31 December 2026)

**New**
- **Smaller copies for sending:** in Files, a right click on pictures or films makes a smaller copy, or a GIF from a film. The original stays as it is
- **Your voice in screen recordings**, alone or together with the sound of the computer (Super+Shift+5, Options)
- What you copied can still be pasted after its app is closed (on Arch)

**Repaired**
- Clearing the clipboard history in Settings also empties the clipboard itself

## 1.1.0 (31 December 2026)

**New**
- **Mix your own setup:** take the bar, Dashboard, Dock, widgets, lock screen and style from different setups, see it at once, and save it under your own name (Settings › Theme & colours)
- **Breaks and bedtime:** reminders to rest your eyes, to move and to go to bed (Settings › Screen time). A break you take by yourself counts
- **GNOME's apps:** Video Player for films, and Calculator, Clocks, Calendar, Document Scanner, Disk Usage, Disks and (on Arch) Pika Backup come with NexusOS, also with an update. Several films at once and music still play in mpv
- **Copy code:** a message with a login code gets a button that copies it
- QR codes: Super+Shift+X over one copies what it says
- Screenshot of an area with the keyboard alone: arrows, Shift and Ctrl with arrows, Enter
- The touchpad can go off while a mouse is connected (Settings › Mouse & touchpad)
- A colour profile (ICC) for each screen (Settings › Displays)
- DNS servers and search domains for a Wi-Fi network (Settings › Wi-Fi, the network you are in)

**Better**
- Recording the screen takes a small part of the processor: the video chip does the work where there is one
- An update does not start on an almost full disk, and the computer does not go to sleep in the middle of one

**Repaired**
- The end of a screen recording is no longer cut off when nothing moves, and a recording of a screen that is off can be stopped

## 1.0.5 (31 December 2026)

**New**
- Hide apps from the app screen with a right click or <kbd>Ctrl+H</kbd> in a search; Settings › Apps shows them again
- Every language and region out of the box, English (India) among them: Settings › Region & language finds them by typing. Region (dates, numbers, currency, paper) is a choice of its own, and there are more ways to write the date
- Wi-Fi: "Connect automatically" for each saved network

**Repaired**
- Mission Control: a window dragged to another screen is seen there under the pointer, and glides to its place when it is dropped
- "Show seconds" works, in the bar and in the clocks on the desktop
- Wi-Fi without internet says so: "Connected, secured, no internet"
- Caps Lock and Num Lock show their message at every press; the volume and brightness keys also when they are already at the end
- The charger is heard the moment it goes in or out, not seconds later, and "Charging" or "On battery" shows with it
- Settings › Shortcuts no longer offers to change Alt+Tab, which works only as it is
- The app screen shows messages, also when something failed
- Glass Island, Night Glass and Terminal: a hidden dock comes out at the screen edge and stays while the pointer is on it
- A mistake in `custom/keybinds.lua` no longer brings old shortcuts back
- The switch of Cloudflare WARP no longer flips back while it connects
- Settings › Apps no longer moves under the pointer while its last list loads
- Night Glass and Glass Island: no text shines through the heading at the top of a Settings page
- Pictures of windows in Mission Control keep up to date after the clock was set back

**Inside**
- One place for each thing: docks, players, weather and switches of the setups, shortcuts and settings of Hyprland, dialogs that choose an app, and what both installers do. About 2,600 lines fewer
- Spotlight and Mission Control: each part of the screen has a file of its own (27 of them), so the two main files are a third to almost half shorter

## 1.0.4 (31 December 2026)

**New**
- The volume keys keep the balance between left and right
- AVIF pictures as wallpaper
- Tab goes from field to field on the Dashboard's Board and in the overlay, also out of the notes

**Memory and work for nobody**
- Changing the setup while its bar is still loading no longer leaves a whole Dashboard in memory
- A closed Dashboard or tooltip no longer draws the whole desktop again when a number in it changes

**Repaired**, more than 300 faults, among them
- Windows: a tile, a column or a dialog comes back from full screen and from the Dock to its old place and size, in every order; when a dialog closes, its own window has the keyboard; an app opened over a full-screen window stays in view
- Remote desktop: current FreeRDP programs can connect; a screen that goes away or a failed connection no longer ends the server; copying many files loses none; a new copy during a transfer is pasted
- Calendar: "this and all following" changes every date; days without a midnight (Egypt, Chile, Lebanon, Cuba) are the right day
- Notifications: a click on a call in Night Glass no longer presses its first button; a message changed by its app counts as new; one the app took back goes away
- Notes and tasks: a note cannot be saved over another one; a double click removes or ticks one task, not two
- Music: with the balance at one side nothing plays louder than the limit; the player that still plays has the controls; live streams and songs without a title work
- Desktop widgets keep working beside an open window; only the ones it covers pause
- Light or dark mode chosen by hand holds after the shell starts again, until the schedule changes it
- Screenshots and recordings take the window in front and exactly the area that was chosen
- Wallpapers: files that are no picture and half downloads are refused, very large ones work, photos held upright stay upright everywhere
- Setups: Large text, small screens, many tray icons, long lists and right-to-left languages in all of them
- Lock screen: the clock in languages with digits of their own, the song instead of the timer

## 1.0.3 (31 December 2026)

**New**
- Top bar: only the desktops in the middle; network, battery, date and time at the right; the rest shows only when it matters. The Dashboard opens in the corner below
- Dashboard: a Clipboard page and a System page (load, heat, remote access, own services, what uses the most memory). Settings › Top bar chooses the pages
- "Reopen windows after a restart" also brings back full screen, minimised windows, the normal size of maximised ones, and the place of a terminal that opens by itself
- Slow movements on the touchpad: the pointer follows from the first millimetre and at an even speed

**Memory and work for nobody**
- Closing windows and panels while the screens are off no longer holds graphics memory in Hyprland (it was 4 to 8 MB each time)
- Lists, pictures and chat messages that are not needed any more are let go; timers, scenes and scans rest while the screens are off
- Programs started by a panel end with it; downloads that were given up, failed screenshots and changed folders leave nothing running

**Repaired**, more than 700 faults, among them
- Restart or shut down: Cancel really cancels, and holding Enter no longer skips the countdown
- An update that loads the desktop again waits until the lock screen is open
- Settings: installs, password questions and VPN files go on when you leave the page
- Clipboard: Super+V shows the list before its pictures, long texts can be copied, a row always acts on its own entry
- Wi-Fi networks with accents in their name can be joined
- Bars at the bottom and the sides, right-to-left languages, several and scaled screens: panels, tips and pictures in the right place
- Setups: nothing stays open or running after a change to another one
- Assistant and chat: messages are not mixed up, an answer that was cleared stops
- Drives: "safe to unplug" only when every part of the drive is free
- Desktop: a dead shell is started again without the memory limit of its watchdog
- Installers: only one at a time; one that was stopped in the middle can go on or go back; space and permissions are checked before anything is installed

## 1.0.2 (30 December 2026)

**New**
- One title bar per window, the same in every app that allows it. Apps you install later follow by themselves; `nexus-app-bars --list` shows each one, `--undo` puts their own settings back
- A label under the buttons of a title bar says what they do and names the shortcut; a maximised window shows a restore button
- Remote desktop: the camera of the other computer can be used here (steps in the README of nexus-rdp)
- The line around windows is 2 px wide in the styles NexusOS, Glass and Tiles; the corners of the screen are square while a window is maximised

**Repaired**, more than 180 faults, among them
- Letters typed right after Alt+Tab or into the search of Mission Control are no longer lost
- Displays: a new scale, resolution or orientation leaves no gap and no overlap between two displays
- Settings: time zone, 12-hour times in other languages, Wi-Fi switch, proxy and VPN files, keypad shortcuts, printers
- Bar, Dock, notifications: terminal apps start, notifications that are updated stay, saved Wi-Fi networks are recognised
- Search: `log(8,2)`, `2(3+4)`, pounds, m² and µm; linked folders; names and texts in older encodings
- Chat: saving an edited message keeps it, models on this computer can ask to run a command, and you approve it
- Wallpapers: search, "Random", light and dark without the picture file, `.MOV` files; weather icons where the sun sets after midnight
- The hot corner does nothing on the lock screen; the keyboard layout fits the console keymap
- Remote desktop: the wallpaper follows the size of the window, shaking the pointer makes it grow
- Installers: uninstalling keeps your pictures, setups and later changes; running the installer again brings missing files back

## 1.0.1 (30 December 2026)

**New**
- Previous wallpaper: in the menu of the desktop and in Settings, up to 20 steps
- A phone number can be sent to the phone with LocalSend, or called with KDE Connect

**Safety**
- The touchpad driver is built only from the source whose checksum is known; after a new libinput the standard driver is in use until NexusOS has its checksum
- New remote desktop passwords have at least 8 characters; one that is set keeps working
- Ejecting an encrypted drive locks it again

**Repaired**
- Letters typed right after Alt+Tab or a choice in Mission Control go to the chosen window
- An app that activates itself while you type asks for attention instead of taking the keyboard
- Windows stay on the screen after a change of scale, resolution, rotation or screen
- Mission Control: swapped desktops keep their maximised windows, and it lets go when Hyprland does not answer
- Tall and wide windows no longer open exactly on each other
- Windows of the overlay change their size at the corners and stay on the screen
- Buttons of the bar open on release, sliders glide, and Reduce motion stops the last moving parts
- Volume: raising it above 100 % no longer lowers it, and it is heard again when it was muted
- A microphone made by a program shows its real state
- Reminders, unit sums, repeating events in opened calendar files, and names of files from a Mac
- Area screenshots choose a window with a click, and show no overlay
- A picture of more than 1 MB can be the profile picture
- Settings keeps much less memory after each page

## 1.0.0 (30 December 2026)

The first numbered version: nine desktop setups, Spotlight, Mission Control, dashboard, Settings, lock screen, guide book, floating and tiled windows,
installers for Arch Linux and Ubuntu. New compared with the last weeks:

**Safety**
- File names, font names, drive names, song titles and other text from outside can no longer run as a command or load a web address
- Links in messages and chats open web pages and mail only; a linked file is shown in its folder
- The chat asks before it changes a setting or sends your settings to an online service, and runs exactly the command it showed
- "Local only" and "Off" for AI features stop every request to online services, also for wallpapers
- Keys and chat text are no longer visible in the list of running programs, and keys are never saved in a chat

**When something goes wrong**
- `./install.sh back`: the version before the last update, without a download
- `./install.sh report`: one file with what a bug report needs, without personal data
- An update that stopped half way can be started again; a full disk is noticed before anything changes
- Damaged settings, setups, reminders and shortcuts files: the last good copy is used and nothing of yours is thrown away

**For everyone**
- Buttons, switches and tabs answer Tab, Space and Return, and have names for a screen reader
- Text and accent colours are easier to read in light, dark and high contrast
- Reduce motion stops the waves of sliders and progress bars

**Everyday**
- GTK 3 programs follow light, dark and new colours while they are open
- The dashboard opens with less work, and shows network speeds at once
- The message for a newly connected display appears
- Settings: the switch for Qt apps works, options nobody used are gone, and battery rows show only on a computer with a battery

**Known limits**
- `back` does not return system packages to older versions
- Lua settings of Hyprland take effect at the next login
- The names for screen readers have been checked in the code, not with a screen reader in daily use
