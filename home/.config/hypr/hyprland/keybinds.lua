require("hyprland.lib")
require("hyprland.variables")
if is_file_exists(HOME .. "/.config/hypr/custom/variables.lua") then
    require("custom.variables")
end

local qsScripts = "$HOME/.config/quickshell/$qsConfig/scripts"
local hyprScripts = "$HOME/.config/hypr/hyprland/scripts"
local qsIpcCall = "qs -c $qsConfig ipc call"
local qsIsAlive = qsIpcCall .. " TEST_ALIVE"

hl.bind("SUPER_L", hl.dsp.global("quickshell:workspaceNumber"), { ignore_mods = true, transparent = true })
hl.bind("SUPER_R", hl.dsp.global("quickshell:workspaceNumber"), { ignore_mods = true, transparent = true })
hl.bind("SUPER_L", hl.dsp.global("quickshell:workspaceNumber"),
    { ignore_mods = true, transparent = true, release = true })
hl.bind("SUPER_R", hl.dsp.global("quickshell:workspaceNumber"),
    { ignore_mods = true, transparent = true, release = true })
hl.bind("SUPER + A", hl.dsp.global("quickshell:sidebarLeftToggle"), { description = "Shell: Dashboard (left sidebar if sidebar.left.enable)" })
hl.bind("SUPER + ALT + A", hl.dsp.global("quickshell:sidebarLeftToggleDetach"))
hl.bind("SUPER + B", hl.dsp.global("quickshell:sidebarLeftToggle"))
hl.bind("SUPER + O", hl.dsp.global("quickshell:assistantToggle"), { description = "Shell: Assistant (Dashboard if no agent is set up)" })
hl.bind("SUPER + N", hl.dsp.global("quickshell:sidebarRightToggle"), { description = "Shell: Dashboard notifications (right sidebar if sidebar.right.enable)" })
hl.bind("SUPER + Slash", hl.dsp.global("quickshell:cheatsheetToggle"), { description = "Shell: Toggle cheatsheet" })
hl.bind("SUPER + K", hl.dsp.global("quickshell:oskToggle"), { description = "Shell: Toggle on-screen keyboard" })
hl.bind("SUPER + M", hl.dsp.global("quickshell:mediaControlsToggle"), { description = "Shell: Toggle media controls" })
hl.bind("SUPER + G", hl.dsp.global("quickshell:overlayToggle"), { description = "Shell: Toggle widget overlay" })
hl.bind("CTRL + ALT + Delete", hl.dsp.global("quickshell:sessionToggle"), { description = "Shell: Toggle session menu" })
hl.bind("SUPER + J", hl.dsp.global("quickshell:barToggle"), { description = "Shell: Toggle bar" })
hl.bind("CTRL + ALT + Delete", hl.dsp.exec_cmd(qsIsAlive .. " || pkill wlogout || wlogout -p layer-shell"))
hl.bind("SHIFT + SUPER + ALT + Slash", hl.dsp.exec_cmd("qs -p $HOME/.config/quickshell/$qsConfig/welcome.qml"))

-- the shell's own global shortcuts (caelestia binds brightnessUp/Down the same way): no
-- `qs ipc call` client process per press and per auto-repeat (the watchdog restarts a dead shell)
hl.bind("XF86MonBrightnessUp", hl.dsp.global("quickshell:brightnessIncrease"),
    { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.global("quickshell:brightnessDecrease"),
    { locked = true, repeating = true })
-- Caps Lock / Num Lock have no compositor event; the shell reads the keyboard LEDs once
-- per press (services/lockkeys/LockKeys.qml) for the lock-screen warning and the island feedback
hl.bind("Caps_Lock", hl.dsp.global("quickshell:lockKeysChanged"), { ignore_mods = true, transparent = true, non_consuming = true, locked = true })
hl.bind("Num_Lock", hl.dsp.global("quickshell:lockKeysChanged"), { ignore_mods = true, transparent = true, non_consuming = true, locked = true })
-- Volume Up unmutes first (GNOME / macOS / Windows), and both keep the left/right balance
for key, how in pairs({ XF86AudioRaiseVolume = "up 2 1.5", XF86AudioLowerVolume = "down 2" }) do
    hl.bind(key, hl.dsp.exec_cmd("bash ~/.config/quickshell/nexus/scripts/media/volume.sh " .. how), { locked = true, repeating = true })
end

hl.bind("CTRL + SUPER + T", hl.dsp.global("quickshell:wallpaperSelectorToggle"),
    { description = "Shell: Change wallpaper" })
hl.bind("CTRL + SUPER + ALT + T", hl.dsp.global("quickshell:wallpaperSelectorRandom"),
    { description = "Shell: Random wallpaper" })
hl.bind("CTRL + SUPER + SHIFT + D", hl.dsp.global("quickshell:toggleLightDark"),
    { description = "Shell: Toggle light/dark mode" })
hl.bind("CTRL + SUPER + T", hl.dsp.exec_cmd(qsIsAlive .. " || " .. qsScripts .. "/colors/switchwall.sh"))
-- starts the shell parts that are not running; if all are, it restarts all of them
hl.bind("CTRL + SUPER + R", hl.dsp.exec_cmd("$HOME/.local/bin/nexus-qs-keeper --key"),
    { description = "Shell: Restart widgets" })

--##! Utilities
--# Screenshot, Record, OCR, Color picker, Clipboard history
-- cliphist in Spotlight: search, pictures, Enter pastes, Ctrl+P pins, Del removes
hl.bind("SUPER + V", hl.dsp.global("spotlight:clipboard"), { description = "Clipboard history (Spotlight)" })
hl.bind("SUPER + Period", hl.dsp.global("spotlight:emoji"), { description = "Utilities: Emoji >> clipboard" })
hl.bind("SUPER + SHIFT + S", hl.dsp.global("quickshell:regionScreenshot"), { description = "Utilities: Screen snip" })
hl.bind("SUPER + SHIFT + S",
    hl.dsp.exec_cmd(qsIsAlive .. " || pidof slurp || hyprshot --freeze --clipboard-only --mode region --silent"))
hl.bind("SUPER + SHIFT + A", hl.dsp.global("quickshell:regionSearch"), { description = "Utilities: Google Lens" })
hl.bind("SUPER + SHIFT + A", hl.dsp.exec_cmd(qsIsAlive .. " || pidof slurp || " .. hyprScripts .. "/snip_to_search.sh"))
--# OCR
hl.bind("SUPER + SHIFT + X", hl.dsp.global("quickshell:regionOcr"),
    { description = "Utilities: Character recognition >> clipboard" })
hl.bind("SUPER + SHIFT + T", hl.dsp.global("quickshell:screenTranslate"),
    { description = "Utilities: Translate screen content" })
hl.bind("SUPER + SHIFT + X", hl.dsp.exec_cmd(
    qsIsAlive ..
    " || pidof slurp || { f=$(mktemp -p \"${XDG_RUNTIME_DIR:-/tmp}\" ocr.XXXXXX) && grim -g \"$(slurp $SLURP_ARGS)\" \"$f\" && tesseract \"$f\" stdout -l $(tesseract --list-langs | awk 'NR>1{print $1}' | tr '\\n' '+' | sed 's/+$//') | wl-copy; rm -f \"$f\"; }"
))
--# Color picker
hl.bind("SUPER + SHIFT + C", hl.dsp.exec_cmd("hyprpicker -a"),
    { description = "Utilities: Pick color #RRGGBB >> clipboard" })
--# Recording stuff
hl.bind("SUPER + SHIFT + R", hl.dsp.global("quickshell:regionRecord"),
    { description = "Utilities: Record region (no sound)" })
hl.bind("SUPER + SHIFT + R", hl.dsp.exec_cmd(qsIsAlive .. " || " .. qsScripts .. "/videos/record.sh"))
hl.bind("SUPER + ALT + R", hl.dsp.global("quickshell:regionRecord"))
hl.bind("SUPER + ALT + R", hl.dsp.exec_cmd(qsIsAlive .. " || " .. qsScripts .. "/videos/record.sh"))
hl.bind("SUPER + SHIFT + ALT + R", hl.dsp.exec_cmd(qsScripts .. "/videos/record.sh --fullscreen --sound"),
    { description = "Utilities: Record screen (with sound)" })
--# Fullscreen screenshot
-- Print keys like GNOME (capture.sh: grim + wl-copy + notification with Open):
--   Print = whole screen, saved to Pictures/Screenshots and copied · CTRL+Print = whole screen, clipboard only
--   ALT+Print = the focused window, saved and copied · SHIFT+Print = pick an area (the region selector)
local capture = "CAPTURE_NOWAIT=1 bash ~/.config/quickshell/nexus/modules/ii/captureBar/capture.sh shot "
hl.bind("Print", hl.dsp.exec_cmd(capture .. "screen folder 0"), { description = "Utilities: Screenshot (saved and copied)" })
hl.bind("CTRL + Print", hl.dsp.exec_cmd(capture .. "screen clipboard 0"), { description = "Utilities: Screenshot to clipboard" })
hl.bind("ALT + Print", hl.dsp.exec_cmd(capture .. "active folder 0"), { description = "Utilities: Screenshot of the window" })
hl.bind("SHIFT + Print", hl.dsp.global("quickshell:regionScreenshot"), { description = "Utilities: Screenshot of an area" })
--# AI (requires a running ollama model)
if installed("ollama") then
    hl.bind("SUPER + SHIFT + ALT + mouse:273", hl.dsp.exec_cmd(hyprScripts .. "/ai/primary-buffer-query.sh"),
        { description = "Utilities: Generate AI summary for selected text" })
end

--##! Screen
--# Zoom
local function zoomfunction(value)
    local zoomvalue = tonumber(hl.get_config("cursor.zoom_factor")) or 1
    -- the same 4x ceiling as Settings > Accessibility > Zoom
    if (zoomvalue + value) > 4.0 then
        hl.config({ cursor = { zoom_factor = 4.0 } })
    elseif (zoomvalue + value) < 1.0 then
        hl.config({ cursor = { zoom_factor = 1.0 } })
    else
        hl.config({ cursor = { zoom_factor = zoomvalue + value } })
    end
end
hl.bind("SUPER + Minus", function() zoomfunction(-0.3) end, { repeating = true, description = "Screen: Zoom out" })
hl.bind("SUPER + Equal", function() zoomfunction(0.3) end, { repeating = true, description = "Screen: Zoom in" })

--# Zoom with keypad
hl.bind("SUPER + code:82", function() zoomfunction(-0.3) end, { repeating = true })
hl.bind("SUPER + code:86", function() zoomfunction(0.3) end, { repeating = true })

--##! Media
-- the media keys act on the player the bar shows. (playerctl alone picks one by itself: with two
-- open, Pause could start the silent one while the music went on.)
for _, b in ipairs({ { "XF86AudioNext", "next" }, { "XF86AudioPrev", "previous" },
                     { "XF86AudioPlay", "play-pause" }, { "XF86AudioPause", "play-pause" },
                     { "SUPER + SHIFT + N", "next", "Media: Next track" },
                     { "SUPER + SHIFT + B", "previous", "Media: Previous track" },
                     { "SUPER + SHIFT + P", "play-pause", "Media: Play/pause media" },
                     { "SUPER + SHIFT + ALT + mouse:275", "previous" }, { "SUPER + SHIFT + ALT + mouse:276", "next" } }) do
    hl.bind(b[1], hl.dsp.exec_cmd("bash ~/.config/quickshell/nexus/scripts/media/key.sh " .. b[2]),
        { locked = not b[1]:find("mouse") or nil, description = b[3] })
end
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_SINK@ toggle"), { locked = true })
hl.bind("SUPER + SHIFT + M", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_SINK@ toggle"),
    { locked = true, description = "Media: Toggle mute" })
hl.bind("ALT + XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_SOURCE@ toggle"))
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_SOURCE@ toggle"), { locked = true })
hl.bind("SUPER + ALT + M", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_SOURCE@ toggle"),
    { description = "Media: Toggle mic" })

--#!
--##! Window
--# Focusing
hl.bind("SUPER + mouse:272", hl.dsp.window.drag(), { mouse = true, description = "Window: Move" })
hl.bind("SUPER + mouse:274", hl.dsp.window.drag(), { mouse = true })
hl.bind("SUPER + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Window: Resize" })
--#/# bind = SUPER + ←/↑/→/↓,, -- Focus in direction
for i = 1, 4 do
    local arrowkey = { "Left", "Right", "Up", "Down" }
    local focusdir = { "l", "r", "u", "d" }
    hl.bind("SUPER + " .. arrowkey[i], hl.dsp.focus({ direction = focusdir[i] }),
        { description = "Window: Focus " .. arrowkey[i] })
end
for i = 1, 2 do
    local arrowkey = { "BracketLeft", "BracketRight" }
    local focusdir = { "l", "r" }
    hl.bind("SUPER + " .. arrowkey[i], function() NXFRONT.go(focusdir[i]) end)
end
--#/# bind = SUPER + SHIFT, ←/↑/→/↓,, -- Move in direction
for i = 1, 4 do
    local arrowkey = { "Left", "Right", "Up", "Down" }
    local focusdir = { "l", "r", "u", "d" }
    hl.bind("SUPER + SHIFT + " .. arrowkey[i], hl.dsp.window.move({ direction = focusdir[i] }),
        { description = "Window: Move " .. arrowkey[i] })
end

hl.bind("SUPER + Q", hl.dsp.window.close(), { description = "Window: Close" })
hl.bind("ALT + F4", hl.dsp.window.close()) -- (in the virtual machine mode the guest gets it)
hl.bind("SUPER + SHIFT + ALT + Q", hl.dsp.exec_cmd("hyprctl kill"), { description = "Window: Force-close a window" })

--# Window split ratio
--#/# binde = SUPER, ;/',, -- Adjust split ratio
hl.bind("SUPER + Semicolon", function() if NXTILE then NXTILE.share("-") end end, { repeating = true }) -- custom/tiling.lua
hl.bind("SUPER + Apostrophe", function() if NXTILE then NXTILE.share("+") end end, { repeating = true })
--# Positioning mode
-- back from tiled to where and as large as it was (custom/wm.lua)
hl.bind("SUPER + ALT + Space", function() if NXTILE and NXTILE.one then NXTILE.one() else NXWM.float_tile() end end, { description = "Window: Float/Tile" })
hl.bind("SUPER + D", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }),
    { description = "Window: Maximize" })
hl.bind("SUPER + F", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }),
    { description = "Window: Fullscreen" })
hl.bind("SUPER + ALT + F", hl.dsp.window.fullscreen_state({ internal = 0, client = 3, action = "toggle" }),
    { description = "Window: Fullscreen spoof" })
hl.bind("SUPER + ALT + P", hl.dsp.window.pin(), { description = "Window: Pin" })
-- like Windows: laptop screen only / duplicate / extend / second screen only (modules/ii/displayMode); press again to move
hl.bind("SUPER + P", hl.dsp.global("quickshell:displayModeCycle"), { description = "Project: laptop / duplicate / extend / second screen" })

--#/# bind = SUPER+ALT, Hash,, -- Send to workspace -- (1, 2, 3,...), to the same one SUPER + the number goes to
-- (the number row by name, the keypad by key code)
local keypad = { 87, 88, 89, 83, 84, 85, 79, 80, 81, 90 }
for i = 1, 10 do
    local go = hl.dsp.window.move({ workspace = i, follow = false })
    hl.bind("SUPER + ALT + " .. (i % 10), go, { description = "Window: Send to workspace " .. i })
    hl.bind("SUPER + ALT + code:" .. keypad[i], go)
end

--# #/# bind = SUPER+SHIFT, Scroll ↑/↓,, -- Send to workspace left/right
for i = 1, 4 do
    local key = { "SUPER + SHIFT + mouse_", "SUPER + ALT + mouse_" }
    local keycombos = { key[1] .. "up", key[1] .. "down", key[2] .. "up", key[2] .. "down" }
    local prefix = { "r-", "r+", "r-", "r+" }
    hl.bind(keycombos[i], hl.dsp.window.move({ workspace = prefix[i] .. "1" }))
end

--#/# bind = SUPER+SHIFT, Page_↑/↓,, -- Send to workspace left/right
for i = 1, 2 do
    local keydirs = { "Up", "Down" }
    local prefix = { "r-", "r+" }
    local descdir = { "left", "right" }
    hl.bind("SUPER + SHIFT + Page_" .. keydirs[i], hl.dsp.window.move({ workspace = prefix[i] .. "1" }), {description = "Window: Send to workspace " .. descdir[i]})
end
for i = 1, 4 do
    local key = { "SUPER + ALT + Page_", "CTRL + SUPER + SHIFT + " }
    local keycombos = { key[1] .. "down", key[1] .. "up", key[2] .. "Right", key[2] .. "Left" }
    local prefix = { "r+", "r-", "r+", "r-" }
    hl.bind(keycombos[i], hl.dsp.window.move({ workspace = prefix[i] .. "1" })) -- # [hidden]
end

hl.bind("SUPER + ALT + S",
    hl.dsp.window.move({ workspace = "special:special", follow = false }), { description = "Window: Send to scratchpad" })
hl.bind("CTRL + SUPER + S", hl.dsp.workspace.toggle_special("special"))

--##! Workspace
--# Switching
--#/# bind = SUPER, Hash,, -- Focus workspace -- (1, 2, 3,...)
-- Brings that desktop to the screen you are on (laptop, external or Remote Desktop) instead of jumping to the screen that shows it.
-- By key code, so it works with any layout. (With the name of the key as well, every press counted twice.)
for i = 1, 10 do
    local go = hl.dsp.focus({ workspace = i, on_current_monitor = true })
    hl.bind("SUPER + code:" .. (9 + i), go, { description = "Workspace: Focus " .. i })
    hl.bind("SUPER + code:" .. keypad[i], go)
end

--#/# bind = CTRL+SUPER, ←/→,, -- Focus left/right
--#/# bind = CTRL+SUPER+ALT, ←/→,, -- # [hidden] Focus busy left/right
for i = 1, 2 do
    local keys = { "Left", "Right" }
    local prefix = { "r-", "r+" }
    local descdir = { "left", "right" }
    hl.bind("CTRL + SUPER + " .. keys[i], hl.dsp.focus({ workspace = prefix[i] .. "1" }), {description = "Workspace: Focus " .. descdir[i]})
end
for i = 1, 2 do
    local keys = { "Left", "Right" }
    local prefix = { "m-", "m+" }
    hl.bind("CTRL + SUPER + ALT + " .. keys[i], hl.dsp.focus({ workspace = prefix[i] .. "1" }))
end
--#/# bind = SUPER, Page_↑/↓,, -- Focus left/right
for i = 1, 4 do
    local key = { "SUPER + Page_Down", "SUPER + Page_Up" }
    local keycombos = { key[1], key[2], "CTRL + " .. key[1], "CTRL + " .. key[2] }
    local prefix = { "r+", "r-", "r+", "r-" }
    hl.bind(keycombos[i], hl.dsp.focus({ workspace = prefix[i] .. "1" }))
end
--#/# bind = SUPER, Scroll ↑/↓,, -- Focus left/right
-- on the screen you are on ("+1" and "-1" jump to whichever screen shows that desktop)
for key, step in pairs({ ["SUPER + mouse_down"] = 1, ["SUPER + mouse_up"] = -1, ["CTRL + SUPER + BracketRight"] = 1, ["CTRL + SUPER + BracketLeft"] = -1 }) do
    hl.bind(key, function() NXG.step(step) end) -- custom/gestures.lua
end
hl.bind("CTRL + SUPER + mouse_down", hl.dsp.focus({ workspace = "r+1" }))
hl.bind("CTRL + SUPER + mouse_up", hl.dsp.focus({ workspace = "r-1" }))
--## Special
hl.bind("SUPER + S", hl.dsp.workspace.toggle_special("special"), { description = "Workspace: Toggle scratchpad" })
hl.bind("SUPER + mouse:275", hl.dsp.workspace.toggle_special("special"))
hl.bind("CTRL + SUPER + Up", hl.dsp.focus({ workspace = "r-5" }))
hl.bind("CTRL + SUPER + Down", hl.dsp.focus({ workspace = "r+5" }))

--##! Virtual machines
hl.define_submap("virtual-machine", function()
    hl.bind("SUPER + ALT + F1", function()
        local currentsubmap = hl.get_current_submap()
        if currentsubmap == "virtual-machine" then
            hl.dispatch(hl.dsp.exec_cmd(
                "notify-send 'Virtual machine mode is off' 'The shortcuts work again' -a 'Hyprland'"))
            hl.dispatch(hl.dsp.submap("reset"))
        elseif currentsubmap == "" then
            hl.dispatch(hl.dsp.exec_cmd(
                "notify-send 'Virtual machine mode is on' 'The shortcuts are off. Super+Alt+F1 turns them on again' -a 'Hyprland'"))
            hl.dispatch(hl.dsp.submap("virtual-machine"))
        end
    end, { submap_universal = true })
end)

--##! Session
hl.bind("SUPER + L", hl.dsp.exec_cmd("loginctl lock-session"), { description = "Session: Lock" })
hl.bind("SUPER + SHIFT + L", hl.dsp.exec_cmd("systemctl suspend || loginctl suspend"),
    { description = "Session: Sleep" }) -- Sleep
-- hl.bind("switch:on:Lid Switch", hl.dsp.exec_cmd("systemctl suspend || loginctl suspend"), {locked = true} ) -- # [hidden] Suspend when laptop lid is closed; uncomment if the system does not do it by itself

hl.bind("CTRL + SHIFT + ALT + SUPER + Delete", hl.dsp.exec_cmd("$HOME/.config/quickshell/nexus/scripts/session/leave-key.sh shutdown"),
    { description = "Session: Shut down" }) -- # [hidden] Power off

--##! Apps
hl.bind("SUPER + Return", hl.dsp.exec_cmd(terminal), { description = "App: Terminal" })
hl.bind("SUPER + T", hl.dsp.exec_cmd(terminal))
hl.bind("CTRL + ALT + T", hl.dsp.exec_cmd(terminal))
hl.bind("SUPER + E", hl.dsp.exec_cmd(fileManager), { description = "App: File manager" })
hl.bind("SUPER + W", hl.dsp.exec_cmd(browser), { description = "App: Browser" })
hl.bind("SUPER + C", hl.dsp.exec_cmd(codeEditor), { description = "App: Code editor" })
if installed("wps") or installed("onlyoffice-desktopeditors") or installed("libreoffice") then
    hl.bind("CTRL + SUPER + SHIFT + ALT + W", hl.dsp.exec_cmd(officeSoftware), { description = "App: Office software" })
end
hl.bind("SUPER + X", hl.dsp.exec_cmd(textEditor), { description = "App: Text editor" })
hl.bind("CTRL + SUPER + V", hl.dsp.exec_cmd(volumeMixer), { description = "App: Volume mixer" })
hl.bind("SUPER + I", hl.dsp.exec_cmd(settingsApp), { description = "App: Settings app" })
hl.bind("CTRL + SHIFT + Escape", hl.dsp.exec_cmd(taskManager), { description = "App: Task manager" })

--# Other
--## Give the window a small, fixed size
hl.bind("CTRL + SUPER + Backslash", hl.dsp.window.resize({ x = 640, y = 480, "exact" }))
