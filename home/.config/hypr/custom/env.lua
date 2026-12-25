
-- accessibility (AT-SPI) is ON so Orca and other assistive tools can read apps. Settings → Accessibility →
-- "Screen reader support" off creates ~/.config/nexusos/a11y-off, which restores the old per-app opt-out.
if is_file_exists(HOME .. "/.config/nexusos/a11y-off") then
    hl.env("NO_AT_BRIDGE", "1")
    hl.env("GTK_A11Y", "none")
end

-- what keys may do on the lock screen: before everything that binds keys
if is_file_exists(HOME .. "/.config/hypr/custom/lockrule.lua") then
    require("custom.lockrule")
end

-- NexusOS Settings: lets the Settings app remap shortcuts and gestures (must load before keybinds)
if is_file_exists(HOME .. "/.config/hypr/custom/settings-ui-lib.lua") then
    require("custom.settings-ui-lib")
end

-- NexusOS boot splash: the very first thing Hyprland shows is a static copy of the
-- splash scene (swaybg on the background layer), so no empty frame ever appears
-- between the Plymouth splash, the animated session splash and the lock screen.
-- Registered here, before the execs files, so it is the first exec.
-- boot-lock-guard.sh removes it once the lock screen is up.
hl.layer_rule({ match = { namespace = "wallpaper" }, no_anim = true })  -- swaybg: appear instantly
if is_file_exists("/var/lib/nexus-splash/assets/static.png") then
    hl.on("hyprland.start", function() hl.exec_cmd("swaybg -m fill -i /var/lib/nexus-splash/assets/static.png") end)
end
-- NexusOS boot splash hand-over: Plymouth was only deactivated by nexus-session (its
-- last frame stays on screen until Hyprland draws); now that Hyprland owns the display,
-- let Plymouth exit. Scoped sudo rule: /etc/sudoers.d/zz-nexus-plymouth-handoff
if is_file_exists("/usr/local/bin/nexus-session") then
    hl.on("hyprland.start", function() hl.exec_cmd("sh -c 'sleep 0.3; sudo -n /usr/bin/plymouth quit --retain-splash'") end)
end

-- Qt apps use qt6ct + Darkly with the NexusOS palette (no Plasma); colours written by
-- ~/.config/nexusos/theme/nexus-qt.py into ~/.config/qt6ct/colors/NexusOS.conf
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")

-- cursor theme for apps (XWayland and Qt apps read these; without them they fell back to the
-- default X cursor at another size). Settings → Accessibility → Cursor size updates them live.
hl.env("XCURSOR_THEME", "Bibata-Modern-Classic")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

-- Ubuntu: ~/.local/bin first on PATH (nexus-* helpers, matugen), once per session
if not is_file_exists("/etc/arch-release") then
    local bin, p = os.getenv("HOME") .. "/.local/bin", os.getenv("PATH") or "/usr/local/bin:/usr/bin:/bin"
    if not (":" .. p .. ":"):find(":" .. bin .. ":", 1, true) then hl.env("PATH", bin .. ":" .. p) end
end
-- Hyprland 0.56 does not reach graphical-session.target by itself, 0.57 does (hyprland-session.target).
-- Without it the user services that restart crashed parts of the shell never start.
do
    local maj, min = tostring(hl.version and hl.version() or ""):match("(%d+)%.(%d+)")
    if (tonumber(maj) or 0) == 0 and (tonumber(min) or 0) < 57 then
        hl.on("hyprland.start", function()
            hl.exec_cmd("sh -c 'sleep 3; systemctl --user -q is-active graphical-session.target || systemctl --user start nexus-session.target'")
        end)
        hl.on("hyprland.shutdown", function() os.execute("systemctl --user --no-block stop nexus-session.target 2>/dev/null") end)
    end
end
