hl.bind("CTRL+SUPER+ALT+Slash", hl.dsp.exec_cmd("xdg-open ~/.config/hypr/custom/keybinds.lua"), {description = "Edit user keybinds"} )

-- NexusOS extras (Mac + Windows habits)
hl.bind("SUPER + Space", hl.dsp.global("spotlight:toggle"), { description = "Spotlight search" })
-- SUPER tap opens Spotlight's all-apps view
hl.bind("SUPER + SUPER_L", hl.dsp.global("spotlight:appsTap"), { release = true, description = "Spotlight: all apps" })
hl.bind("SUPER + SUPER_R", hl.dsp.global("spotlight:appsTap"), { release = true })
hl.bind("SUPER + H", hl.dsp.global("quickshell:guideToggle"), { description = "Shell: Guide book" })
hl.bind("SUPER + CTRL + H", function() NXMIN.minimize() end, { description = "Minimize window" })  -- custom/minimize.lua
hl.bind("SUPER + Y", function() if NXTILE then NXTILE.toggle() end end, { description = "Window: Switch between floating and tiling" })  -- custom/tiling.lua
hl.bind("SUPER + SHIFT + Y", function() if NXTILE then NXTILE.next() end end, { description = "Window: Next tiling style" })
hl.bind("SUPER + SHIFT + H", hl.dsp.workspace.toggle_special("minimized"), { description = "Show minimized windows" })

-- macOS-style Mission Control (gestures, SUPER/ALT+Tab)
require("custom.mission")

-- Windows 11-style Snap (drag to edges / top centre, SUPER+arrows, SUPER+Z)
require("custom.snap")

-- SUPER+L locks; so does SUPER+SHIFT+L.
if not pcall(require, "custom.lock") then
    pcall(hl.unbind, "SUPER + SHIFT + L")
    hl.bind("SUPER + SHIFT + L", hl.dsp.exec_cmd("loginctl lock-session"), { description = "Session: Lock" })
end

-- SUPER+SHIFT+V = paste without formatting (macOS Paste and Match Style, PowerToys)
hl.bind("SUPER + SHIFT + V", hl.dsp.exec_cmd("$HOME/.local/bin/nexus-paste-plain"), { description = "Utilities: Paste as plain text" })

-- SUPER+D and SUPER+ALT+D = show desktop; again brings the windows back (Windows, KDE, GNOME). SUPER+Up, a double click on
-- the title bar and its button enlarge a window.
if is_file_exists(HOME .. "/.config/hypr/custom/desktops.lua") then
    require("custom.desktops")   -- names for desktops
end
if is_file_exists(HOME .. "/.config/hypr/custom/showdesktop.lua") then
    require("custom.showdesktop")
    pcall(hl.unbind, "SUPER + D")
    hl.bind("SUPER + D", function() NXDESK.toggle() end, { description = "Show desktop" })
end

-- SUPER+SHIFT+5 = screenshot / recording toolbar (macOS Cmd+Shift+5; modules/ii/captureBar)
hl.bind("SUPER + SHIFT + 5", hl.dsp.global("quickshell:captureToolbar"), { description = "Utilities: Screenshot and recording toolbar" })

-- power button = power menu (logind HandlePowerKey=ignore, long press still shuts down:
-- /etc/systemd/logind.conf.d/91-nexus-powerkey.conf). wlogout only if the shell is not answering.
hl.bind("XF86PowerOff", hl.dsp.global("quickshell:sessionToggle"), { description = "Session: Power menu" })
hl.bind("XF86PowerOff", hl.dsp.exec_cmd("qs -c nexus ipc call TEST_ALIVE || pkill wlogout || wlogout -p layer-shell"))

-- the laptop Fn keys the kernel reports but nothing handled: Fn+F7 touchpad on/off
-- (GNOME/KDE behaviour, with a short notice) and the display-switch key = SUPER+P (Windows Fn+F5).
NX_TOUCHPAD = NX_TOUCHPAD or { on = true }
function NX_TOUCHPAD.set(state) -- also from the shell (services/TouchpadGuard.qml); true when there is one
    local found = false
    for _, d in ipairs(hl.get_devices() or {}) do
        local n = d.name or ""
        local l = n:lower()
        if l:match("touchpad") or l:match("trackpad") or l:match("glidepoint") or l:match("bcm5974") then -- ALPS, older MacBooks
            hl.device({ name = n, enabled = state })
            NX_TOUCHPAD.on, found = state, true
        end
    end
    return found
end
local function nx_touchpad(state)
    if state == nil then state = not NX_TOUCHPAD.on end
    local said = not NX_TOUCHPAD.set(state) and "No touchpad found" or state and "Touchpad on" or "Touchpad off"
    hl.dispatch(hl.dsp.exec_cmd("notify-send -a System -i input-touchpad -t 1500 -h int:transient:1 "
        .. "-h string:x-canonical-private-synchronous:nexus-touchpad '" .. said .. "'"))
end
hl.bind("XF86TouchpadToggle", function() nx_touchpad() end, { description = "Touchpad on/off" })
hl.bind("XF86TouchpadOn", function() nx_touchpad(true) end)
hl.bind("XF86TouchpadOff", function() nx_touchpad(false) end)
hl.bind("XF86Display", hl.dsp.global("quickshell:displayModeCycle"))

-- taking a window to another desktop (SUPER+SHIFT+Page keys, SUPER+ALT+number): it stays in sight, or the bar says where it
-- went. Without this file they go the plain way (hyprland/keybinds.lua).
if is_file_exists(HOME .. "/.config/hypr/custom/carry.lua") then
    require("custom.carry")
end

-- NexusOS server mode: the lid never suspends (system keeps running).
-- Lid closed: with an external display the built-in panel turns off and the external one becomes
-- the only screen (docked); without one the panel just blanks (DPMS). Lid open: back as before.
-- (custom/displays.lua; falls back to plain DPMS if it isn't loaded)
hl.bind("switch:on:Lid Switch", function()
    if NXD then NXD.lid(true) else hl.dispatch(hl.dsp.dpms({ action = "disable" })) end
end, { locked = true, submap_universal = true })
hl.bind("switch:off:Lid Switch", function()
    if NXD then NXD.lid(false) else hl.dispatch(hl.dsp.dpms({ action = "enable" })) end
end, { locked = true, submap_universal = true })

-- all desktop setups as pictures: pick one to switch (modules/ii/setupSwitcher)
hl.bind("SUPER + SHIFT + W", hl.dsp.global("quickshell:setupSwitcherToggle"), { description = "Shell: Switch setup" })

-- NexusOS Focus mode: dim all but the focused window, Do Not Disturb, pomodoro (modules/ii/focusMode)
hl.bind("SUPER + F12", hl.dsp.global("quickshell:focusModeToggle"), { description = "Focus mode" })

-- NexusOS Settings app: generated settings (keep last so they override everything above)
if is_file_exists(HOME .. "/.config/hypr/custom/settings-ui.lua") then
    require("custom.settings-ui")
end
