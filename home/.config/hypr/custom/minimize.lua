-- the minimize button of apps that draw their own header (GTK/libadwaita, Chromium CSD) works like
-- SUPER+CTRL+H and the termbar's minimize: the window goes to special:minimized.
-- Hyprland itself neither offers minimize to xdg apps nor handles their request; the xdgminimize plugin
-- (~/src/nexus-hyprplugins/xdgminimize, rebuilt by nexus-update) advertises the capability and forwards
-- xdg_toplevel.set_minimized to the `window.minimize` event handled here.
local so = os.getenv("HOME") .. "/.local/lib/hypr/libxdgminimize.so"
pcall(hl.plugin.load, so)

-- One way in and out for every minimize button, key and list (bar button, SUPER+CTRL+H, app header, Dock, Alt+Tab, Mission):
--   NXMIN.minimize(address)   the window flies into its Dock icon
--   NXMIN.restore(address)    it comes back from there onto the desktop you are on, already focused
-- The picture that flies is drawn by Mission's overlay (quickshell/mission/shell.qml, "flights"), which asks for the
-- real window to go (NXMIN.hide) or to appear (NXMIN.reveal) once its picture covers it. Without an answer in time the
-- window is moved the plain way, so nothing depends on the overlay running.
-- Behaviour after GNOME Shell windowManager.js _minimizeWindow / _unminimizeWindow and KWin's Squash effect.
NXMIN = NXMIN or {}
NXMIN.wait = NXMIN.wait or {}      -- address -> pending fallback timer
NXMIN.coming = NXMIN.coming or {}  -- address -> restore announced, the window follows within 30 ms
NXMIN.pins = NXMIN.pins or {}      -- address -> true: it was on all desktops when it was minimized
local LIMBO = "special:minimized"
NXMIN.tiles = NXMIN.tiles or {}    -- address -> its place among the tiles (custom/arrange.lua)
local still = require("custom.still")
local arrange = require("custom.arrange")

local function get(addr) return hl.get_window("address:" .. addr) end
local function tag(addr, t) hl.dispatch(hl.dsp.window.tag({ tag = t, window = "address:" .. addr })) end
local function later(ms, fn) return hl.timer(fn, { timeout = ms, type = "oneshot" }) end
local function done(addr)
    local t = NXMIN.wait[addr]
    if t then t:set_enabled(false) end
    NXMIN.wait[addr] = nil
    return t ~= nil
end
local function on(v) return v == true or v == 1 end
local function tagged(w, name)
    for _, t in ipairs(type(w.tags) == "table" and w.tags or {}) do if t:gsub("%*$", "") == name then return true end end
    return false
end

-- can the overlay show it? animations on, and the window's desktop is the one on its screen
local function visible(w)
    local ws, m = w.workspace, w.monitor
    return ws and m and not ws.special and m.active_workspace and m.active_workspace.id == ws.id
end
local function animated() return on(hl.get_config("animations.enabled")) end

local function announce(kind, w)
    local m, tags = w.monitor, {}
    for _, t in ipairs(type(w.tags) == "table" and w.tags or {}) do tags[#tags + 1] = (t:gsub("[|%c]", "")) end
    hl.dispatch(hl.dsp.event(table.concat({ "mini:" .. kind, w.address, m.name,
        math.floor(w.at.x - m.x), math.floor(w.at.y - m.y), math.floor(w.size.x), math.floor(w.size.y),
        tonumber(hl.get_config("plugin.hyprbars.bar_height")) or 0, tonumber(hl.get_config("decoration.rounding")) or 0,
        w.fullscreen or 0, table.concat(tags, ","), ((w.class or ""):gsub("[|%c]", "")), ((w.title or ""):gsub("%c", " ")) }, "|")))
end

-- the plain move, without the slide when `quiet`
function NXMIN.hide(addr, quiet)
    done(addr)
    local w = get(addr)
    if not w or (w.workspace and w.workspace.name == LIMBO) then return end
    if quiet ~= false then tag(addr, "+nx-still") end
    NXMIN.pins[addr] = w.pinned and not (NXCARRY and NXCARRY.holds and NXCARRY.holds(addr)) or nil
    if w.pinned then hl.dispatch(hl.dsp.window.pin({ action = "disable", window = "address:" .. addr })) end -- a pinned window cannot leave its desktop
    NXMIN.tiles[addr] = arrange.out(w, function()
        hl.dispatch(hl.dsp.window.move({ workspace = LIMBO, follow = false, window = "address:" .. addr }))
    end)
    later(quiet ~= false and 120 or 1, function() if get(addr) then tag(addr, "-nx-hid"); tag(addr, "-nx-still") end end)
end

-- back from the Dock: on all desktops again (Mission Control, which moves the window itself, calls it too)
function NXMIN.repin(addr)
    if NXMIN.pins[addr] and get(addr) then hl.dispatch(hl.dsp.window.pin({ action = "enable", window = "address:" .. addr })) end
    NXMIN.pins[addr] = nil
end

function NXMIN.minimize(addr)
    local w = addr and get(addr) or hl.get_active_window()
    if not w or not w.mapped then return end
    if NXWM and NXWM.owner then w = NXWM.owner(w) end      -- its dialog goes along; alone it would leave a window that takes no keys
    local a = w.address
    if w.workspace and w.workspace.name == LIMBO then return end
    if NXMIN.wait[a] then
        if not tagged(w, "nx-hid") then return end       -- on its way back from the Dock: it turns round; already leaving: nothing to do
        done(a)
    end
    if not animated() or not visible(w) then return NXMIN.hide(a, false) end
    NXMIN.wait[a] = later(180, function() NXMIN.hide(a, false) end)
    announce("min", w)
end

function NXMIN.reveal(addr)
    done(addr)
    if NXMIN.coming[addr] then NXMIN.coming[addr] = "shown" return end   -- no picture after all: it comes visible
    if not get(addr) then return end
    tag(addr, "-nx-hid")
    later(120, function() if get(addr) then tag(addr, "-nx-still") end end)
end

function NXMIN.restore(addr, to)
    local w = addr and get(addr)
    if w and NXWM and NXWM.owner then w = NXWM.owner(w); addr = w.address end      -- a dialog comes with its window, as it went
    if w and NXMIN.wait[addr] and w.workspace and w.workspace.name ~= LIMBO then   -- changed your mind before it had left
        done(addr)
        if tagged(w, "nx-hid") then NXMIN.wait[addr] = later(700, function() NXMIN.reveal(addr) end) end     -- asked twice: still unseen
        announce("restore", w)
        return true
    end
    if not w or not w.workspace or w.workspace.name ~= LIMBO then return false end
    if NXDESK and NXDESK.leave then pcall(NXDESK.leave) end      -- "show desktop" is on: back to the real one first
    local mon = hl.get_active_monitor()
    local cur = hl.get_active_workspace()
    to = to or (cur and cur.id)
    if not to or to < 1 then return false end
    local target = "address:" .. addr
    local sp = hl.get_active_special_workspace and hl.get_active_special_workspace(mon)
    local peek = sp and sp.name == LIMBO              -- the minimized windows are being shown: it is on screen already
    local fly = animated() and not peek and cur and cur.id == to
    local function come(hid)
        if not get(addr) then return end
        if hid then tag(addr, "+nx-still"); tag(addr, "+nx-hid") end
        local room = require("custom.room")
        local from = room.known(get(addr).monitor)
        local tiles, placed = NXMIN.tiles[addr], false
        NXMIN.tiles[addr] = nil
        if tiles and not get(addr).floating then
            if peek then hl.dispatch(hl.dsp.workspace.toggle_special("minimized")); peek = false end    -- it would get the layout messages
            still(function() placed = arrange.back(get(addr), tiles, to) end)
        end
        if not placed then hl.dispatch(hl.dsp.window.move({ workspace = to, follow = false, window = target })) end
        room.settle(get(addr), from)                  -- the screen can be a smaller one now
        if peek then hl.dispatch(hl.dsp.workspace.toggle_special("minimized")) end
        still(function()
            hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = target }))
            if NXWM and NXWM.focus then NXWM.focus(addr) else hl.dispatch(hl.dsp.focus({ window = target })) end
        end)
        NXMIN.repin(addr)
    end
    if NXMIN.coming[addr] then return true end
    if not fly then come(false) return true end
    done(addr)
    NXMIN.wait[addr] = later(700, function() NXMIN.reveal(addr) end)
    if not (w.monitor and mon and w.monitor.name == mon.name) then     -- it changes screens: its new place is known after the move
        come(true)
        announce("restore", get(addr))
        return true
    end
    -- The picture needs about 30 ms to reach the screen. Window, focus and pointer change when it leaves the Dock, not
    -- before it: else the screen twitches first and then rests.
    NXMIN.coming[addr] = "hidden"
    announce("restore", w)
    later(30, function()
        local how = NXMIN.coming[addr]
        NXMIN.coming[addr] = nil
        come(how == "hidden")
    end)
    return true
end

-- Esc leaves the view of minimized windows (SUPER+SHIFT+H), as it leaves Mission Control. The key is taken from the apps
-- only while that view is on the screen you are on.
function NXMIN.view_open()
    local sp = hl.get_active_special_workspace and hl.get_active_special_workspace(hl.get_active_monitor())
    return sp ~= nil and sp.name == LIMBO
end
function NXMIN.watch_view() if NXMIN.esc then NXMIN.esc:set_enabled(NXMIN.view_open()) end end
function NXMIN.leave_view()
    if NXMIN.view_open() then hl.dispatch(hl.dsp.workspace.toggle_special("minimized")) end
    NXMIN.watch_view()
end
if not NXMIN.esc then
    NXMIN.esc = hl.bind("Escape", function() NXMIN.leave_view() end)
    NXMIN.esc:set_enabled(false)
    hl.on("workspace.special_active", function() later(1, NXMIN.watch_view) end)
    hl.on("monitor.focused", function() later(1, NXMIN.watch_view) end)
    later(1, NXMIN.watch_view)
end

if not NXMIN.rules then
    NXMIN.rules = true
    hl.window_rule({ name = "nexus-min-still", match = { tag = "nx-still" }, no_anim = true })
    hl.window_rule({ name = "nexus-min-hid", match = { tag = "nx-hid" }, opacity = "0 override 0 override 0 override" })
    hl.on("window.close", function(w) if w then NXMIN.pins[w.address], NXMIN.tiles[w.address] = nil, nil end end)
    -- the config was read again while a window was on its way out of the Dock: nobody would show it any more
    later(1, function()
        for _, w in ipairs(hl.get_windows and hl.get_windows() or {}) do
            if not NXMIN.wait[w.address] and tagged(w, "nx-hid") then tag(w.address, "-nx-hid"); tag(w.address, "-nx-still") end
        end
    end)
    -- through NXMIN, so running this file again updates the handler without adding a second one
    local maj, min = tostring(hl.version and hl.version() or ""):match("(%d+)%.(%d+)")
    if (tonumber(maj) or 0) > 0 or (tonumber(min) or 0) >= 57 then -- the event exists since Hyprland 0.57
        hl.on("window.minimize", function(w, minimized) return NXMIN.on_request(w, minimized) end)
    end
end
function NXMIN.on_request(w, minimized)
    if not w or minimized == false then return end
    NXMIN.minimize(w.address)
end
