# Changes

`./install.sh update` installs the newest version, `./install.sh back` returns to the one before.

## 1.0.0 (30 December 2026)

The first numbered version: eight desktop setups, Spotlight, Mission Control, dashboard, Settings, lock screen, guide book, floating and tiled windows,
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
