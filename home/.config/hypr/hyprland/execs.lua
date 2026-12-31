-- put former exec-once commands inside the func and former exec commands outside
hl.on("hyprland.start", function ()

    -- Bar, wallpaper
    -- through nexus-qs-run (exit code -> ~/.cache/nexus/qs-exit.log, output -> rotating qs-nexus.log)
    hl.exec_cmd("$HOME/.local/bin/nexus-qs-run")
    hl.exec_cmd("$HOME/.config/hypr/custom/scripts/__restore_video_wallpaper.sh")

    -- Core components (authentication, lock screen, notification daemon)
    -- gnome-keyring is started by its systemd user socket (gnome-keyring-daemon.socket);
    -- a second `--start` here only logs "The Secret Service was already initialized" at every login.
    hl.exec_cmd("hypridle")
    hl.exec_cmd("dbus-update-activation-environment --all")
    hl.exec_cmd("sleep 1 && dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")

    -- on-screen keyboard and paste: at login its service can start before this user may use /dev/uinput, and gives up
    hl.exec_cmd("sleep 2; systemctl --user reset-failed ydotool.service; systemctl --user start ydotool.service")

    -- Clipboard: history
    -- store only; no `qs ipc` client per copy (~60 ms CPU each). The shell's Cliphist
    -- refreshes on its own (Quickshell clipboardTextChanged), Spotlight reads cliphist when it opens.
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch $HOME/.local/bin/nexus-cliphist-image") -- images over 5 MB stay out of history
    -- what was copied stays when its app closes, up to 5 MB. What a password manager marks as secret does not
    hl.exec_cmd("command -v wl-clip-persist >/dev/null && exec wl-clip-persist --clipboard regular --ignore-event-on-error --selection-size-limit 5242880 --all-mime-type-regex '(?i)^(?!x-kde-passwordManagerHint).+$'")

    -- Cursor
    hl.exec_cmd("hyprctl setcursor Bibata-Modern-Classic 24")
end)
