-- NexusOS window manners: dialogs, attention, bells, minimized windows, system popups.
-- Loaded from the end of custom/rules.lua (after every placement rule). Behaviour modelled on GNOME/mutter and
-- macOS; see ~/.config/nexusos/CREDITS.md.
NXWM = NXWM or {}
local URGENT = os.getenv("HOME") .. "/.config/hypr/custom/scripts/nexus-attention.sh"

-- Modal dialogs are tagged so the handlers below can find them (the Lua window object has no modal/parent field).
hl.window_rule({ name = "nexus-tag-modal", match = { modal = true }, tag = "+nx-modal" })

-- Picture-in-picture never takes the keyboard (macOS): you keep typing in the browser that opened it.
hl.window_rule({ name = "nexus-pip-nofocus", match = { title = "^([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture)(.*)$" }, no_initial_focus = true })

-- Hyprland's own popups: the yearly donation reminder and the "Hyprland was updated" news window are not part of NexusOS.
hl.config({ ecosystem = { no_update_news = true, no_donation_nag = true } })

-- The pointer hides while you type and comes back when the mouse moves (macOS).
hl.config({ cursor = { hide_on_key_press = true } })

-- "App is not responding" (hyprland-dialog): a plain prompt, so no compositor title bar with an empty title
-- and minimize / maximize buttons on it.
if hl.plugin and hl.plugin.hyprbars then
    hl.window_rule({ name = "nexus-nobar-anr", match = { class = "^(hyprland-dialog)$" }, ["hyprbars:no_bar"] = true })
end

-- File pickers and save dialogs that apps open themselves (Qt, GTK3) go over their window too: hyprland/rules.lua
-- centres them on the screen by title. Hyprland centres them on the parent (or on the screen when there is none,
-- e.g. the portal's picker); X11 dialogs keep that rule.
hl.window_rule({ name = "nexus-dialog-on-parent", match = { xwayland = false, title = "^(Open File|Select a File|Open Folder|Save As|Library|File Upload|Choose wallpaper)(.*)$|^(.*)(wants to save|wants to open)$" }, center = false })

-- A maximized window fills the screen up to its edges: no round corners, line or shadow, which leave a cut look there.
hl.window_rule({ name = "nexus-max-flush", match = { fullscreen_state_internal = 1 }, rounding = 0, border_size = 0, no_shadow = true })
-- A tiled one keeps the gap to the edge of the screen otherwise (a floating one never has it).
hl.workspace_rule({ workspace = "f[1]", gaps_out = 0 })

-- Videos keep their shape when you resize the player (QuickTime, Celluloid): no black bars.
hl.window_rule({ name = "nexus-mpv-aspect", match = { class = "^(mpv)$" }, keep_aspect_ratio = true })

-- A new window opens on the desktop it was launched from, even if you switched desktops while it was starting
-- (GNOME; Hyprland's default). 0 had it land on, and take focus on, whatever desktop you were on by then.
hl.config({ misc = { initial_workspace_tracking = 1 } })

local function has_tag(w, t)
    local ok, tags = pcall(function() return w.tags end)
    if not ok or type(tags) ~= "table" then return false end
    for _, x in ipairs(tags) do
        if x == t or x == t .. "*" then return true end
    end
    return false
end
NXWM.has_tag = has_tag

local function shq(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end   -- an app picks its own class

local function regular_ws(w)
    local ws = w and w.workspace
    if not ws or not ws.id or ws.id < 1 or ws.special then return nil end
    return ws
end

local floated = {}  -- address -> place and size before it was tiled (see 7)
local before = {}   -- the same, kept after it floats again
local docked = {}   -- address -> true: in the Dock (see 6)
local opened = {}   -- address -> time of the map (s), to ignore the activation every app makes at startup

-- 1. A modal dialog of an app whose windows are all on ONE other desktop opens there, with its parent, and
--    asks for attention (GNOME).
function NXWM.follow_parent(addr)
    local w = hl.get_window("address:" .. addr)
    if not w or not w.mapped or not has_tag(w, "nx-modal") then return end
    local ws = regular_ws(w)
    if not ws or not w.pid or w.pid <= 0 then return end
    local target = nil
    for _, o in ipairs(hl.get_windows() or {}) do
        if o.address ~= w.address and o.pid == w.pid and o.mapped then
            local ows = o.workspace
            if not ows or not ows.id then return end
            if ows.id == ws.id then return end              -- a window of the app is here: stay
            if ows.special or ows.id < 1 then goto continue end
            if target and target ~= ows.id then return end  -- windows on several desktops: can't tell the parent
            target = ows.id
        end
        ::continue::
    end
    if not target then return end
    hl.dispatch(hl.dsp.window.move({ workspace = target, follow = false, window = "address:" .. addr }))
    NXWM.attention(addr, true)
end

-- 2. A modal dialog stays above its parent: clicking the parent raises the dialog again (GNOME attaches modal
--    dialogs, macOS sheets can't be covered). Before, the dialog dropped behind the parent and the app looked frozen.
function NXWM.raise_modals(w)
    if not w or not w.pid or w.pid <= 0 or has_tag(w, "nx-modal") then return 0 end
    local ws = regular_ws(w) or w.workspace
    if not ws then return 0 end
    local n = 0
    for _, o in ipairs(hl.get_workspace_windows(ws.id) or {}) do
        if o.address ~= w.address and o.pid == w.pid and o.mapped and o.floating and has_tag(o, "nx-modal") then
            hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = "address:" .. o.address }))
            n = n + 1
        end
    end
    return n
end

-- 3. Attention: a window that asks for it (urgency hint, activation that did not get focus, a bell in a
--    background terminal) and is not the active window shows "“App” is ready" with Show (GNOME). Once per
--    window per 15 s; the activation every app makes when it first maps is ignored.
local last = {}
function NXWM.attention(addr, force)
    local w = hl.get_window("address:" .. addr)
    if not w or not w.mapped then return end
    local a = hl.get_active_window()
    if a and a.address == w.address then return end
    local t = os.time()
    if not force and opened[addr] and math.abs(t - opened[addr]) < 2 then return end
    if last[addr] and math.abs(t - last[addr]) < 15 then return end     -- abs: the clock may be set back by hours after the start
    last[addr] = t
    hl.dispatch(hl.dsp.exec_cmd(URGENT .. " " .. addr .. " " .. shq(w.class ~= "" and w.class or (w.initial_class or ""))))
end

-- 4. Activating a minimized window (a link opened in the browser, an app brought forward) restores it onto
--    the desktop you're on (macOS / GNOME). Before, Hyprland opened the whole "minimized" overlay instead.
local pending = {}
function NXWM.restore_minimized(w)
    local ws = w and w.workspace
    if not ws or ws.name ~= "special:minimized" then return false end
    if NXMIN and NXMIN.restore then return NXMIN.restore(w.address) end   -- custom/minimize.lua: comes back out of the Dock
    local mon = hl.get_active_monitor()
    local cur = hl.get_active_workspace()
    if not cur or not cur.id or cur.id < 1 then return false end
    local target = "address:" .. w.address
    hl.dispatch(hl.dsp.window.move({ workspace = cur.id, follow = false, window = target }))
    local sp = hl.get_active_special_workspace and hl.get_active_special_workspace(mon)
    if sp and sp.name == "special:minimized" then hl.dispatch(hl.dsp.workspace.toggle_special("minimized")) end
    hl.dispatch(hl.dsp.focus({ window = target }))
    return true
end

-- 4a. A program that brings itself to the front while you type does not get the rest of the word: it asks for attention
--     instead (focus stealing prevention of KWin and mutter, which compare the time of the last key, too). Enter, Tab, Esc
--     and shortcuts end the typing, and so does the pointer: what comes to the front then was called.
local typing, keys, seen, hand = false, 0, 0, nil
if NXWM.typing_timer then NXWM.typing_timer:set_enabled(false); NXWM.typing_timer = nil end     -- it knows the variables of the last load
local QUIET = 600      -- ms without a key after which nobody is typing any more; checked in steps of this, so up to twice
local typed = {}       -- by the place of the key (evdev + 8): digits, letters and signs, Space, Backspace, the number block
for _, r in ipairs({ { 10, 22 }, { 24, 35 }, { 38, 49 }, { 51, 61 }, { 65, 65 }, { 79, 91 }, { 94, 94 } }) do
    for k = r[1], r[2] do typed[k] = true end
end
local neutral = { [50] = true, [62] = true, [66] = true, [108] = true }       -- Shift, Caps Lock, AltGr
local function place() local p = hl.get_cursor_pos(); return p and math.floor(p.x) .. " " .. math.floor(p.y) end
function NXWM.on_key(code, _, state)
    if state ~= 1 or neutral[code] then return end
    if not typed[code] then typing = false return end
    keys, hand = keys + 1, place()
    if typing then return end
    typing = true
    if NXWM.typing_timer then return NXWM.typing_timer:set_enabled(true) end
    NXWM.typing_timer = hl.timer(function()
        if not typing or keys == seen then typing = false; NXWM.typing_timer:set_enabled(false) end
        seen = keys
    end, { timeout = QUIET, type = "repeat" })
end
function NXWM.typing() return typing and hand == place() end
-- Hyprland announces the request first and looks at the setting afterwards
local function hold_back()
    local on = hl.get_config("misc.focus_on_activate")
    if on ~= true and on ~= 1 then return end
    hl.config({ misc = { focus_on_activate = false } })
    hl.timer(function() hl.config({ misc = { focus_on_activate = true } }) end, { timeout = 1, type = "oneshot" })
end

function NXWM.on_open(w)
    if not w then return end
    local addr = w.address
    opened[addr] = os.time()
    -- after the open rules, cascade (60 ms) and fullscreen spaces (60 ms)
    hl.timer(function() pcall(NXWM.follow_parent, addr) end, { timeout = 90, type = "oneshot" })
end

function NXWM.on_close(w)
    if not w then return end
    opened[w.address], last[w.address], pending[w.address] = nil, nil, nil
    floated[w.address], before[w.address], docked[w.address] = nil, nil, nil
end

function NXWM.on_urgent(w)
    if not w then return end
    local addr = w.address
    local ws = w.workspace
    if NXWM.typing() then hold_back()
    elseif ws and ws.name == "special:minimized" then pending[addr] = os.time() end
    hl.timer(function() pcall(NXWM.attention, addr) end, { timeout = 200, type = "oneshot" })
end

function NXWM.on_active(w)
    if not w then return end
    local p = pending[w.address]
    if p and os.time() - p <= 1 then
        pending[w.address] = nil
        local ok, done = pcall(NXWM.restore_minimized, w)
        if ok and done then return end
    end
    pcall(NXWM.raise_modals, w)
end

-- 5. The system bell (xdg-system-bell: GTK beeps, kitty) plays the sound theme's bell; Hyprland only reported it.
--    Respects "event sounds" (org.gnome.desktop.sound), at most one bell per second.
local lastbell = 0
function NXWM.on_bell()
    local t = os.time()
    if t == lastbell then return end
    lastbell = t
    hl.dispatch(hl.dsp.exec_cmd(URGENT .. " --bell"))
end

-- 6. Minimizing a window takes its open dialog with it, and restoring brings it back (macOS sheets). Before, a
--    "Save changes?" dialog stayed behind on the desktop, floating over nothing.
for _, w in ipairs(hl.get_windows() or {}) do if w.workspace and w.workspace.name == "special:minimized" then docked[w.address] = true end end
function NXWM.on_move(w)
    if not w or not w.pid or w.pid <= 0 or has_tag(w, "nx-modal") then return end
    local ws = w.workspace
    if not ws or not ws.name then return end
    local minimizing = ws.name == "special:minimized"
    if not minimizing and (ws.special or not ws.id or ws.id < 1) then return end
    -- another window of the app only went to another desktop: the dialog stays in the Dock with its own
    if not minimizing and not docked[w.address] then return end
    docked[w.address] = minimizing or nil
    local mine, home = {}, {}
    for _, o in ipairs(hl.get_windows() or {}) do
        if o.pid == w.pid and o.mapped and o.workspace then
            if has_tag(o, "nx-modal") then mine[#mine + 1] = o else home[o.workspace.name or ""] = true end
        end
    end
    for _, o in ipairs(mine) do
        local on = o.workspace.name or ""
        -- minimizing: dialogs left on a desktop with no other window of the app; restoring: the minimized ones
        local go = (minimizing and on ~= "special:minimized" and not o.workspace.special and not home[on])
            or (not minimizing and on == "special:minimized")
        if go then
            hl.dispatch(hl.dsp.window.move({ workspace = minimizing and "special:minimized" or ws.id, follow = false,
                window = "address:" .. o.address }))
        end
    end
end

-- 7. Tiled and back (SUPER+ALT+Space): a window returns to the place and size it had. Hyprland keeps the size only and
--    puts it in the middle of its tile (KWin keeps both).
function NXWM.float_tile(w)
    w = w or hl.get_active_window()
    if not w or not w.mapped or (w.fullscreen or 0) ~= 0 then return hl.dispatch(hl.dsp.window.float({ action = "toggle" })) end
    local a, target = w.address, "address:" .. w.address
    if w.floating then
        local g = { x = w.at.x, y = w.at.y, w = w.size.x, h = w.size.y, m = w.monitor and w.monitor.name,
            sx = w.monitor and w.monitor.x or 0, sy = w.monitor and w.monitor.y or 0, free = require("custom.room").known(w.monitor) }
        -- a pixel more or less is the app rounding to its own steps, not the user: without this it grows at every round
        local b = before[a]
        if b and b.m == g.m and math.abs(b.x - g.x) + math.abs(b.y - g.y) < 3 and math.abs(b.w - g.w) < 3 and math.abs(b.h - g.h) < 3 then g = b end
        floated[a], before[a] = g, g
        hl.dispatch(hl.dsp.window.float({ action = "disable", window = target }))
        return
    end
    hl.dispatch(hl.dsp.window.float({ action = "enable", window = target }))
    local g = floated[a]
    floated[a] = nil
    if g and w.monitor and g.m == w.monitor.name then     -- on another screen meanwhile: that place does not exist here
        local room, m = require("custom.room"), w.monitor
        local x, y, W, H = g.x - g.sx, g.y - g.sy, g.w, g.h
        local now = room.known(m)
        if g.free and now then x, y, W, H = room.fitted(room.bar(w), x, y, W, H, g.free, now) end     -- the screen got smaller meanwhile
        hl.dispatch(hl.dsp.window.resize({ x = math.floor(W), y = math.floor(H), window = target }))
        hl.dispatch(hl.dsp.window.move({ x = math.floor(x + m.x), y = math.floor(y + m.y), window = target }))
    end
end

-- 8. The keyboard goes back to the window when a panel, menu or list closes. Hyprland gives it to the window under the
--    pointer only: with the pointer on the bar or the wallpaper the window looked active, but no key reached it.
--    A window that opened behind the panel comes first, as on Windows and macOS.
--    Only panels that could take the keyboard count: a message, the volume or a label comes and goes without a trace.
local behind   -- address of the window opened last while a panel had the keyboard
local took = {}     -- address -> true: open panels that could take the keyboard (many let go of it before they close)
local round, press = 0, NXWM.press or {}
NXWM.press = press
local function panel()     -- a panel, menu or list that takes keys is open
    local any = false
    for _, l in ipairs(hl.get_layers()) do
        if l.mapped and (l.keyboard_interactivity or 0) ~= 0 then took[l.address or ""] = true; any = true end
    end
    return any
end
function NXWM.keyboard_back()
    if panel() then return end          -- the keys stay in the one that is still open
    local w, ws = behind and hl.get_window("address:" .. behind) or nil, hl.get_active_workspace()
    if not (w and w.mapped and w.workspace and ws and w.workspace.id == ws.id) then w = hl.get_active_window() end
    if w and w.mapped then     -- the pointer stays where it is
        require("custom.still")(function() hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address })) end)
    end
end
function NXWM.on_layer_opened(l) if l and (l.keyboard_interactivity or 0) ~= 0 then took[l.address or ""] = true end end
local function over(mine)          -- this round is done
    if mine ~= round then return end
    round = round + 1
    if not panel() then behind = nil end
    for _, b in ipairs(press) do b:set_enabled(false) end
end
function NXWM.on_layer_closed(l)
    local a = l and l.address or ""
    typing = false                      -- typed into the panel: what comes to the front now was chosen there
    local had = took[a] or (l and (l.keyboard_interactivity or 0) ~= 0)
    took[a] = nil
    if not had then return end
    round = round + 1
    local mine = round
    for _, b in ipairs(press) do b:set_enabled(true) end
    for _, ms in ipairs({ 40, 150, 400 }) do     -- more than once: its hold on the keyboard can end a little after the panel is gone
        hl.timer(function() if mine == round then NXWM.keyboard_back() end end, { timeout = ms, type = "oneshot" })
    end
    hl.timer(function() over(mine) end, { timeout = 420, type = "oneshot" })
end
-- A click into a window gives it the keyboard by itself, and may open a menu there: leave it alone from then on.
function NXWM.on_press()
    local p, ws = hl.get_cursor_pos(), hl.get_active_workspace()
    if not p or panel() then return end
    for _, w in ipairs(hl.get_windows()) do
        if w.mapped and w.workspace and ws and w.workspace.id == ws.id and p.x >= w.at.x and p.x < w.at.x + w.size.x and p.y >= w.at.y and p.y < w.at.y + w.size.y then return over(round) end
    end
end
function NXWM.on_open_behind(w) if w and panel() then behind = w.address end end
-- another window was chosen meanwhile: that one counts. Reason (Hyprland's eFocusReason): key 2, focus command 4, click 16.
-- When the panel goes, Hyprland activates the old window by itself: that is nobody's choice.
function NXWM.behind_seen(w, reason)
    if w and w.address ~= behind and not panel() and (reason == nil or reason & 22 ~= 0) then behind = nil end
end

-- handlers call through NXWM so a live `hyprctl eval dofile(...)` updates them without registering any twice
NXWM.hooks = NXWM.hooks or {}
if NXWM.hooked then -- an earlier version registered these five under one flag
    for _, ev in ipairs({ "open", "close", "urgent", "active", "bell" }) do NXWM.hooks[ev] = true end
    NXWM.hooked = nil
end
local hv_maj, hv_min = tostring(hl.version and hl.version() or ""):match("(%d+)%.(%d+)")
local has_bell = (tonumber(hv_maj) or 0) > 0 or (tonumber(hv_min) or 0) >= 57 -- window.bell: Hyprland 0.57+
for _, ev in ipairs({ "open", "close", "urgent", "active", "bell", "move_to_workspace" }) do
    if not NXWM.hooks[ev] and (ev ~= "bell" or has_bell) then
        NXWM.hooks[ev] = true
        local fn = ev == "move_to_workspace" and "on_move" or ("on_" .. ev)
        hl.on("window." .. ev, function(...) return NXWM[fn](...) end)
    end
end
if not NXWM.hooks.key then
    NXWM.hooks.key = true
    pcall(hl.on, "input.keyboard.key", function(...) NXWM.on_key(...) end)
end
if not NXWM.hooks.keyboard then
    NXWM.hooks.keyboard = true
    panel()     -- those already open
    hl.on("layer.opened", function(l) NXWM.on_layer_opened(l) end)
    hl.on("layer.closed", function(l) NXWM.on_layer_closed(l) end)
    for _, b in ipairs({ "mouse:272", "mouse:273" }) do
        b = hl.bind(b, function() NXWM.on_press() end, { non_consuming = true })     -- only in the moment after a panel closed
        if b then b:set_enabled(false); press[#press + 1] = b end
    end
    hl.on("window.open", function(w) NXWM.on_open_behind(w) end)
    hl.on("window.active", function(w, reason) NXWM.behind_seen(w, reason) end)
end
pcall(require, "custom.wheel")     -- the wheel goes to the window under a pointer that rests
