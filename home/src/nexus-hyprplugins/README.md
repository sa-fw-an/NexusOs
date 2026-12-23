# NexusOS Hyprland plugins

- `hyprbars`: title bars, changed from hyprwm/hyprland-plugins (draws bars only for windows without their own).
- `snapdrag`: tells the shell when a window is being dragged, for the snap layouts.
- `xdgminimize`: makes the minimize button of GTK and Chromium windows work.

They must be built for the installed Hyprland. `FORCE_PLUGINS=1 nexus-update` builds all three and copies them to `~/.local/lib/hypr`;
`nexus-update` builds them again when Hyprland changed. By hand: `make -C snapdrag`. Without them the desktop works, minus these features.
