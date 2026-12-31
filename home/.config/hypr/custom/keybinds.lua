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
for _, b in ipairs({ { "SUPER + Semicolon", "-" }, { "SUPER + Apostrophe", "+" } }) do
    pcall(hl.unbind, b[1])
    hl.bind(b[1], function() if NXTILE then NXTILE.share(b[2]) end end, { repeating = true })
end
-- back from tiled to where and as large as it was (custom/wm.lua)
pcall(hl.unbind, "SUPER + ALT + Space")
hl.bind("SUPER + ALT + Space", function() if NXTILE and NXTILE.one then NXTILE.one() else NXWM.float_tile() end end, { description = "Window: Float/Tile" })


-- macOS-style Mission Control (gestures, SUPER/ALT+Tab)
require("custom.mission")

-- Windows 11-style Snap (drag to edges / top centre, SUPER+arrows, SUPER+Z)
require("custom.snap")

-- SUPER+scroll and CTRL+SUPER+[ / ] step to the previous/next desktop on the screen you're on.
-- The defaults ("+1"/"-1" by id) jumped focus to whichever screen showed that desktop, e.g. the laptop
-- panel while you work over Remote Desktop.
for _, b in ipairs({ { "SUPER + mouse_down", 1 }, { "SUPER + mouse_up", -1 },
                     { "CTRL + SUPER + BracketRight", 1 }, { "CTRL + SUPER + BracketLeft", -1 } }) do
    pcall(hl.unbind, b[1])
    hl.bind(b[1], function() NXG.step(b[2]) end)  -- custom/gestures.lua
end

-- SUPER+L locks; so does SUPER+SHIFT+L.
if not pcall(require, "custom.lock") then
    pcall(hl.unbind, "SUPER + SHIFT + L")
    hl.bind("SUPER + SHIFT + L", hl.dsp.exec_cmd("loginctl lock-session"), { description = "Session: Lock" })
end
-- CTRL+SUPER+R restarts every shell part (a plain `killall qs` would leave Mission Control and Spotlight dead):
pcall(hl.unbind, "CTRL + SUPER + R")
-- relaunch only the dead instance(s); if all are alive, a full restart (nexus-qs-keeper --key)
hl.bind("CTRL + SUPER + R", hl.dsp.exec_cmd("$HOME/.local/bin/nexus-qs-keeper --key"),
    { description = "Shell: Restart widgets" })
-- SUPER+X text editor: none of the defaults (kate, gnome-text-editor, emacs) is installed
pcall(hl.unbind, "SUPER + X")
hl.bind("SUPER + X", hl.dsp.exec_cmd("~/.config/hypr/hyprland/scripts/launch_first_available.sh 'gnome-text-editor' 'kate' 'kitty -1 micro'"),
    { description = "App: Text editor" })

-- SUPER+V = clipboard history in Spotlight (cliphist: search, image thumbnails, Enter pastes,
-- Ctrl+P pins, Del removes). Replaces the shell clipboard overview and the fuzzel picker.
pcall(hl.unbind, "SUPER + V")
hl.bind("SUPER + V", hl.dsp.global("spotlight:clipboard"), { description = "Clipboard history (Spotlight)" })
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
pcall(hl.unbind, "SUPER + SHIFT + 5")
hl.bind("SUPER + SHIFT + 5", hl.dsp.global("quickshell:captureToolbar"), { description = "Utilities: Screenshot and recording toolbar" })

-- Print keys like GNOME (capture.sh: grim + wl-copy + notification with Open):
--   Print = whole screen, saved to Pictures/Screenshots and copied · CTRL+Print = whole screen, clipboard only
--   ALT+Print = the focused window, saved and copied · SHIFT+Print = pick an area (the region selector)
pcall(hl.unbind, "Print"); pcall(hl.unbind, "CTRL + Print"); pcall(hl.unbind, "ALT + Print"); pcall(hl.unbind, "SHIFT + Print")
local nxCapture = "CAPTURE_NOWAIT=1 bash ~/.config/quickshell/nexus/modules/ii/captureBar/capture.sh shot "
hl.bind("Print", hl.dsp.exec_cmd(nxCapture .. "screen folder 0"), { description = "Utilities: Screenshot (saved and copied)" })
hl.bind("CTRL + Print", hl.dsp.exec_cmd(nxCapture .. "screen clipboard 0"), { description = "Utilities: Screenshot to clipboard" })
hl.bind("ALT + Print", hl.dsp.exec_cmd(nxCapture .. "active folder 0"), { description = "Utilities: Screenshot of the window" })
hl.bind("SHIFT + Print", hl.dsp.global("quickshell:regionScreenshot"), { description = "Utilities: Screenshot of an area" })

-- upstream (end-4) developer test binds sent sample critical
-- notifications on a stray SUPER+ALT+F11/F12/Equal press; the AI-summary mouse bind needs ollama.
local function installed(app) -- Ollama's own installer uses /usr/local/bin, snaps have /snap/bin
    for dir in (os.getenv("PATH") or "/usr/local/bin:/usr/bin"):gmatch("[^:]+") do
        if is_file_exists(dir .. "/" .. app) then return true end
    end
    return false
end
for _, k in ipairs({ "SUPER + ALT + F11", "SUPER + ALT + F12", "SUPER + ALT + Equal" }) do pcall(hl.unbind, k) end
if not installed("ollama") then pcall(hl.unbind, "SUPER + SHIFT + ALT + mouse:273") end
-- CTRL+SHIFT+Escape opens Mission Center (the pinned task manager), like Windows; btop in a
-- terminal stays the fallback.
pcall(hl.unbind, "CTRL + SHIFT + Escape")
hl.bind("CTRL + SHIFT + Escape", hl.dsp.exec_cmd("~/.config/hypr/hyprland/scripts/launch_first_available.sh 'missioncenter' 'gnome-system-monitor' 'kitty -1 btop'"),
    { description = "App: Task manager" })

-- power button = power menu (logind HandlePowerKey=ignore, long press still shuts down:
-- /etc/systemd/logind.conf.d/91-nexus-powerkey.conf). wlogout only if the shell is not answering.
hl.bind("XF86PowerOff", hl.dsp.global("quickshell:sessionToggle"), { description = "Session: Power menu" })
hl.bind("XF86PowerOff", hl.dsp.exec_cmd("qs -c nexus ipc call TEST_ALIVE || pkill wlogout || wlogout -p layer-shell"))

-- the laptop Fn keys the kernel reports but nothing handled: Fn+F7 touchpad on/off
-- (GNOME/KDE behaviour, with a short notice) and the display-switch key = SUPER+P (Windows Fn+F5).
NX_TOUCHPAD = NX_TOUCHPAD or { on = true }
local function nx_touchpad(state)
    if state == nil then state = not NX_TOUCHPAD.on end
    local said = "No touchpad found"
    for _, d in ipairs(hl.get_devices() or {}) do
        local n = d.name or ""
        local l = n:lower()
        if l:match("touchpad") or l:match("trackpad") or l:match("glidepoint") or l:match("bcm5974") then -- ALPS, older MacBooks
            hl.device({ name = n, enabled = state })
            NX_TOUCHPAD.on, said = state, state and "Touchpad on" or "Touchpad off"
        end
    end
    hl.dispatch(hl.dsp.exec_cmd("notify-send -a System -i input-touchpad -t 1500 -h int:transient:1 "
        .. "-h string:x-canonical-private-synchronous:nexus-touchpad '" .. said .. "'"))
end
hl.bind("XF86TouchpadToggle", function() nx_touchpad() end, { description = "Touchpad on/off" })
hl.bind("XF86TouchpadOn", function() nx_touchpad(true) end)
hl.bind("XF86TouchpadOff", function() nx_touchpad(false) end)
hl.bind("XF86Display", hl.dsp.global("quickshell:displayModeCycle"))

-- Volume Up unmutes first (GNOME / macOS / Windows), and both keep the left/right balance
for key, how in pairs({ XF86AudioRaiseVolume = "up 2 1.5", XF86AudioLowerVolume = "down 2" }) do
    pcall(hl.unbind, key)
    hl.bind(key, hl.dsp.exec_cmd("bash ~/.config/quickshell/nexus/scripts/media/volume.sh " .. how), { locked = true, repeating = true })
end

-- the media keys act on the player the bar shows. The defaults ran playerctl, which picks a player by itself: with two
-- open, Pause could start the silent one while the music went on.
for _, b in ipairs({ { "XF86AudioNext", "next" }, { "XF86AudioPrev", "previous" },
                     { "XF86AudioPlay", "play-pause" }, { "XF86AudioPause", "play-pause" },
                     { "SUPER + SHIFT + N", "next", "Media: Next track" },
                     { "SUPER + SHIFT + B", "previous", "Media: Previous track" },
                     { "SUPER + SHIFT + P", "play-pause", "Media: Play/pause media" },
                     { "SUPER + SHIFT + ALT + mouse:275", "previous" }, { "SUPER + SHIFT + ALT + mouse:276", "next" } }) do
    pcall(hl.unbind, b[1])
    hl.bind(b[1], hl.dsp.exec_cmd("bash ~/.config/quickshell/nexus/scripts/media/key.sh " .. b[2]),
        { locked = not b[1]:find("mouse") or nil, description = b[3] })
end

-- SUPER+ALT+1..0 sends the window to the same desktop SUPER+1..0 goes to. (The default counts in tens: from desktop 11
-- on, SUPER+ALT+3 sent it to 13 while SUPER+3 went to 3.)
for i, pad in ipairs({ 87, 88, 89, 83, 84, 85, 79, 80, 81, 90 }) do
    for _, k in ipairs({ "SUPER + ALT + " .. (i % 10), "SUPER + ALT + code:" .. pad }) do
        pcall(hl.unbind, k)
        hl.bind(k, hl.dsp.window.move({ workspace = i, follow = false }),
            not k:find("code") and { description = "Window: Send to workspace " .. i } or nil)
    end
end

-- keyboard fixes
-- SUPER+. opens Spotlight's emoji & symbols
pcall(hl.unbind, "SUPER + Period")
hl.bind("SUPER + Period", hl.dsp.global("spotlight:emoji"), { description = "Utilities: Emoji >> clipboard" })
-- ALT+F4 closes the window (Windows / GNOME habit); the default only shows a notification
-- (the VM submap still passes it through to a guest)
pcall(hl.unbind, "ALT + F4")
hl.bind("ALT + F4", hl.dsp.window.close())
-- the office shortcut does nothing (and shows in the Keyboard shortcuts sheet) while no office suite is installed
if not (installed("wps") or installed("onlyoffice-desktopeditors") or installed("libreoffice")) then
    pcall(hl.unbind, "CTRL + SUPER + SHIFT + ALT + W")
end
-- CTRL+ALT+R started a full-screen recording: an unlisted chord taken from every app (SUPER+SHIFT+ALT+R and the
-- SUPER+SHIFT+5 toolbar still record the screen)
pcall(hl.unbind, "CTRL + ALT + R")

-- taking a window to another desktop (SUPER+SHIFT+Page keys, SUPER+ALT+number): it stays in sight, or the bar says where it
-- went. After the block above, which stays the plain way for the number keys when this file is missing.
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

-- SUPER+1..0 brings that desktop to the screen you're on (laptop, external or Remote Desktop)
-- instead of jumping focus to whichever screen currently shows it.
for i = 1, 10 do
    local codes = { 10, 11, 12, 13, 14, 15, 16, 17, 18, 19 }
    local pad = { 87, 88, 89, 83, 84, 85, 79, 80, 81, 90 }
    -- One bind per key, by key code (works with any layout): the row digit and the numpad key.
    -- (A keysym bind as well made every press dispatch twice.)
    for _, k in ipairs({ tostring(i % 10), "code:" .. codes[i], "code:" .. pad[i] }) do pcall(hl.unbind, "SUPER + " .. k) end
    for _, k in ipairs({ "code:" .. codes[i], "code:" .. pad[i] }) do
        hl.bind("SUPER + " .. k, hl.dsp.focus({ workspace = i, on_current_monitor = true }),
            k == "code:" .. codes[i] and { description = "Workspace: Focus " .. i } or nil)
    end
end

-- SUPER+P = Project, like Windows: Laptop screen only / Duplicate / Extend / Second screen only
-- (nexus shell, modules/ii/displayMode; press again to move). Window pin moves to SUPER+ALT+P.
pcall(hl.unbind, "SUPER + P")
hl.bind("SUPER + P", hl.dsp.global("quickshell:displayModeCycle"), { description = "Project: laptop / duplicate / extend / second screen" })
pcall(hl.unbind, "SUPER + ALT + P")
hl.bind("SUPER + ALT + P", hl.dsp.window.pin(), { description = "Window: Pin" })

-- all desktop setups as pictures: pick one to switch (modules/ii/setupSwitcher)
hl.bind("SUPER + SHIFT + W", hl.dsp.global("quickshell:setupSwitcherToggle"), { description = "Shell: Switch setup" })

-- NexusOS Focus mode: dim all but the focused window, Do Not Disturb, pomodoro (modules/ii/focusMode)
hl.bind("SUPER + F12", hl.dsp.global("quickshell:focusModeToggle"), { description = "Focus mode" })

-- NexusOS Settings app: generated settings (keep last so they override everything above)
if is_file_exists(HOME .. "/.config/hypr/custom/settings-ui.lua") then
    require("custom.settings-ui")
end
