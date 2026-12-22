-- put former exec-once commands inside the func and former exec commands outside
hl.on("hyprland.start", function ()

    -- Bar, wallpaper
-- NexusOS: disabled (weather off / not installed) --     hl.exec_cmd("$HOME/.config/hypr/hyprland/scripts/start_geoclue_agent.sh")
    -- NexusOS: through nexus-qs-run (exit code -> ~/.cache/nexus/qs-exit.log, output -> rotating qs-nexus.log)
    hl.exec_cmd("$HOME/.local/bin/nexus-qs-run")
    hl.exec_cmd("$HOME/.config/hypr/custom/scripts/__restore_video_wallpaper.sh")

    -- Core components (authentication, lock screen, notification daemon)
    -- NexusOS: gnome-keyring is started by its systemd user socket (gnome-keyring-daemon.socket);
    -- a second `--start` here only logged "The Secret Service was already initialized" at every login.
    -- hl.exec_cmd("gnome-keyring-daemon --start --components=secrets")
    hl.exec_cmd("hypridle")
    hl.exec_cmd("dbus-update-activation-environment --all")
    hl.exec_cmd("sleep 1 && dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")

    -- Audio
-- NexusOS: disabled (weather off / not installed) --     hl.exec_cmd("easyeffects --hide-window --service-mode")

    -- Clipboard: history
    --hl.exec_cmd("wl-paste --watch cliphist store")
    -- NexusOS pass1 store only; no `qs ipc` client per copy (~60 ms CPU each). The shell's Cliphist
    -- refreshes on its own (Quickshell clipboardTextChanged), Spotlight reads cliphist when it opens.
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch $HOME/.local/bin/nexus-cliphist-image") -- NexusOS RAM pass: images over 5 MB stay out of history

    -- Cursor
    hl.exec_cmd("hyprctl setcursor Bibata-Modern-Classic 24")
end)
