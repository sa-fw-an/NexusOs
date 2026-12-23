-- macOS-style fullscreen spaces.  Loaded from custom/general.lua.
--
-- Hyprland allows one fullscreen window per workspace, so fullscreening a second window on the same
-- desktop un-fullscreens the first. Here a window that enters real fullscreen (SUPER+F, F11, an app
-- request, a video) is moved to its own new workspace right after its desktop and shown there, so any
-- number of apps can be fullscreen at once, each in its own space (swipe / Mission Control between them).
--   * leaving fullscreen moves it back to its desktop (floating geometry restored) and switches there;
--     the empty space disappears
--   * closing it lands you back on its desktop
--   * a window that is already alone on its desktop fullscreens in place
--   * maximize (title bar button, SUPER+D) is untouched; special workspaces (minimized) are ignored
-- Everything is reconciled from the window's actual state shortly after each event, so our own
-- dispatches cannot loop and apps that flip fullscreen quickly (video players) settle to one action.

local STATE_FILE = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/nexus-fullscreen-spaces"
local SETTLE_MS = 60
local still = require("custom.still")

local spaces = {}   -- address -> { origin = ws id, space = ws id, inplace = bool }
local timers = {}   -- address -> pending oneshot timer (kept referenced)

local function is_fs(w) return w and ((w.fullscreen or 0) & 2) ~= 0 end

local function save()
    local f = io.open(STATE_FILE, "w")
    if not f then return end
    for a, s in pairs(spaces) do
        f:write(string.format("%s %d %d %d\n", a, s.origin, s.space, s.inplace and 1 or 0))
    end
    f:close()
end

local function load()
    local f = io.open(STATE_FILE, "r")
    if not f then return end
    for line in f:lines() do
        local a, o, sp, ip = line:match("^(%S+) (%-?%d+) (%-?%d+) (%d)$")
        if a and hl.get_window("address:" .. a) then
            spaces[a] = { origin = tonumber(o), space = tonumber(sp), inplace = ip == "1" }
        end
    end
    f:close()
end

local function others_on(ws_id, addr)
    for _, o in ipairs(hl.get_workspace_windows(ws_id) or {}) do
        if o.address ~= addr and o.mapped then return true end
    end
    return false
end

-- first workspace id after `from` that does not exist yet (on any monitor)
local function free_id_after(from)
    local used = {}
    for _, ws in ipairs(hl.get_workspaces()) do
        if ws.id then used[ws.id] = true end
    end
    local id = from + 1
    while used[id] do id = id + 1 end
    return id
end

-- NexusOS multi-screen: the user may be on another screen (an external display or a Remote Desktop
-- output) than the window. Only make a new space when the window is on the screen the user is on;
-- jumping focus to a screen they can't see (e.g. a video going fullscreen on the laptop panel while
-- they work over Remote Desktop) would strand their keyboard there.
local function ws_monitor(id)
    for _, x in ipairs(hl.get_workspaces() or {}) do
        if x.id == id then return x.monitor and x.monitor.name end
    end
    return nil
end
local function on_user_monitor(ws_id)
    local m = hl.get_active_monitor()
    local wm = ws_monitor(ws_id)
    return m == nil or wm == nil or m.name == wm
end

local function app_name(w)
    local n = (w.class ~= "" and w.class) or w.initial_class or "Fullscreen"
    n = n:match("([^%.]+)$") or n          -- org.gnome.Nautilus -> Nautilus
    return n:sub(1, 1):upper() .. n:sub(2)
end

local function reconcile(addr)
    local w = hl.get_window("address:" .. addr)
    local s = spaces[addr]
    if not w or not w.mapped then return end
    local ws = w.workspace
    if not ws or ws.special or not ws.id or ws.id <= 0 then return end

    if is_fs(w) then
        if s then
            s.space = ws.id   -- may have been moved by the user (Mission Control drag)
            return
        end
        s = { origin = ws.id, space = ws.id, inplace = true }
        spaces[addr] = s
        if others_on(ws.id, addr) and on_user_monitor(ws.id) then
            s.inplace = false
            s.space = free_id_after(ws.id)
            local target = "address:" .. addr
            hl.dispatch(hl.dsp.window.move({ workspace = s.space, follow = false, window = target }))
            hl.dispatch(hl.dsp.workspace.rename({ workspace = s.space, name = app_name(w) }))
            still(function()
                hl.dispatch(hl.dsp.focus({ workspace = s.space }))
                hl.dispatch(hl.dsp.focus({ window = target }))
            end)
        end
        save()
    elseif s then
        spaces[addr] = nil
        save()
        if s.inplace or ws.id ~= s.space then return end
        local here = hl.get_active_workspace()
        local looking = here and here.id == ws.id
        local target = "address:" .. addr
        -- Hyprland has already restored the pre-fullscreen floating geometry; keep it across the move
        local x, y, ww, hh = w.at.x, w.at.y, w.size.x, w.size.y
        hl.dispatch(hl.dsp.window.move({ workspace = s.origin, follow = false, window = target }))
        if w.floating and (w.fullscreen or 0) == 0 then
            hl.dispatch(hl.dsp.window.move({ x = x, y = y, window = target }))
            hl.dispatch(hl.dsp.window.resize({ x = ww, y = hh, window = target }))
        end
        if looking then
            -- the desktop comes to this screen even if it was moved to another one meanwhile
            still(function()
                hl.dispatch(hl.dsp.focus({ workspace = s.origin, on_current_monitor = true }))
                hl.dispatch(hl.dsp.focus({ window = target }))
            end)
        end
    end
end

local function schedule(addr)
    if timers[addr] then timers[addr]:set_enabled(false) end
    timers[addr] = hl.timer(function()
        timers[addr] = nil
        reconcile(addr)
    end, { timeout = SETTLE_MS, type = "oneshot" })
end

hl.on("window.fullscreen", function(w)
    if not w then return end
    schedule(w.address)
end)

-- apps that start fullscreen (mpv --fs, games)
hl.on("window.open", function(w)
    if w then schedule(w.address) end
end)

hl.on("window.close", function(w)
    if not w then return end
    local s = spaces[w.address]
    if not s then return end
    spaces[w.address] = nil
    save()
    if s.inplace then return end
    local here = hl.get_active_workspace()
    if here and here.id == s.space and not others_on(s.space, w.address) then
        hl.dispatch(hl.dsp.focus({ workspace = s.origin, on_current_monitor = true }))
    end
end)

load()
