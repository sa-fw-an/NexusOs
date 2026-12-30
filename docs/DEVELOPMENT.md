# Changing NexusOS

Read first: [ARCHITECTURE.md](ARCHITECTURE.md), then the rules for [code](../home/.config/nexusos/ENGINEERING.md), and [look](../home/.config/nexusos/DESIGN.md).

## Try a change

`home/` mirrors a home folder: `home/.config/hypr/custom/rules.lua` is installed as `~/.config/hypr/custom/rules.lua`. Change the installed file, look at the
result, then copy the change to the same path under `home/`.

- **Shell (QML):** Quickshell reloads by itself when you save. Errors: `qs -c nexus log -t 100` (also `spotlight` and `mission`).
  Do not save shell files while the screen is locked: the lock screen is part of the same process.
- **Hyprland (Lua):** changed files are read at the next login (automatic reloading is off). `luac -p FILE` finds syntax errors before that,
  `hyprctl configerrors` shows mistakes afterwards.
- **Plugins:** `make -C ~/src/nexus-hyprplugins/snapdrag`, copy the `.so` to `~/.local/lib/hypr/libsnapdrag.so`, then log out and in.
- **One surface alone:** open and close it with `qs -c nexus ipc call`, for example `qs -c nexus ipc call dashboard toggle`.

## Save a change

The installer adapts some lines while it installs (`lib/neutral.py`, `ubuntu/overlay/ubuntu_overlay.py`), so an installed file can differ from the one in
`home/`. Look at the difference first, and copy the whole file only if your change is all there is:

    diff ~/.config/hypr/custom/rules.lua home/.config/hypr/custom/rules.lua
    cp ~/.config/hypr/custom/rules.lua home/.config/hypr/custom/rules.lua
    git diff

Then commit on a branch and open a pull request that says what you changed.

- **Personal data.** Nothing under `home/` may contain your name, home folder, host names, addresses or keys. Use `$HOME`, `%h` (systemd) or
  `Quickshell.env("HOME")`. A file format that knows none of these can say `@HOME@`; the installers fill it in.
- **Default settings.** Never copy your own `config.json` or `mimeapps.list`. The defaults for everyone are in `packages/neutral/`, as a small home folder;
  change them there and in `home/` alike.
- **New files.** A new file or folder is installed only if `ubuntu/overlay/payload.txt` lists it (or a folder above it).
  If it should be in the repository but on nobody's computer, list it in `packages/repo-only.txt`.

## Check a change

    tests/checks.sh                                      # syntax, no keys or personal paths, and all quick tests; GitHub runs this too
    ubuntu/make-tree.sh "$PWD/home" /tmp/nexusos-tree    # do the changes for Ubuntu still fit?
    tests/arch-container.sh                              # the Arch installer, from clone to uninstall
    ubuntu/tests/run-containers.sh 27.04                 # the same for Ubuntu

The last two need Docker, about 3 GB of memory and 10 GB of disk space.

`nexus-lint FILE...` and `nexus-smoke` (both in `home/.local/bin`, not installed by the installer) check code and a running desktop.

## Packages

If a change needs a new program, add it to `packages/desktop.txt` (Arch) and `ubuntu/packages/ubuntu.txt`, and mark it with `?` if the desktop works
without it. Hide or explain the feature when the program is missing.

## Code from other projects

Check that the licence is compatible with GPL-3.0, keep the notice in the file, and add a line to
[CREDITS.md](../home/.config/nexusos/CREDITS.md). MIT and BSD code also needs its copyright line in `THIRD-PARTY-NOTICES.md`.

## Your own AI agent in the sidebar

The left sidebar can chat with any program that speaks the [Agent Client Protocol](https://agentclientprotocol.com). It stays hidden until you name one in `~/.config/nexusos/config.json`:

```json
"sidebar": { "left": { "enable": true } },
"ai": { "agents": [ { "id": "helper", "name": "Helper", "icon": "smart_toy", "command": ["helper", "acp"] } ] }
```

Open it with Super+O or its button in the bar. The agent starts with your first message and stops five minutes after the last use. When it asks for permission, you get buttons to allow or refuse. All settings are in the header of `home/.config/quickshell/nexus/services/assistant/Assistant.qml`.
