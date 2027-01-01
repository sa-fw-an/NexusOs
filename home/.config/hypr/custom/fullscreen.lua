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
local GROW_MS = 330     -- the window has covered the screen by then (animations.lua: windowsMove)
local still = require("custom.still")
local arrange = require("custom.arrange")

-- A window that shrinks has its new, smaller picture long before it is small itself. Hyprland fills the rest by repeating the
-- picture's edge (white blocks on a white edge); scaled to the window instead, the content shrinks evenly with it.
hl.config({ render = { expand_undersized_textures = false } })

local spaces = {}   -- address -> { origin = ws id, space = ws id, inplace = bool, tiles = its neighbours (custom/arrange.lua),
                    --              guests = { windows opened on its space } }
local timers = {}   -- address -> pending oneshot timer (kept referenced)
local leaving = {}  -- the same for a minimised window's space: a fullscreen event must not cancel it

local function is_fs(w) return w and ((w.fullscreen or 0) & 2) ~= 0 end

-- a change of desktop nobody should see: the window covers the screen before and after it
local function unseen(fn)
    hl.animation({ leaf = "workspaces", enabled = false })
    local ok, err = pcall(still, fn)
    if NX_ANIM_APPLY then NX_ANIM_APPLY(NX_ANIM_SCALE or 1) end
    if not ok then error(err, 0) end
end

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

-- Room right after desktop `from`, as on macOS: a full-screen app belongs beside the desktop it came from, not behind
-- the last one. The desktops in between move up one number, with their windows, names and full-screen apps. Workspaces
-- have no order of their own in Hyprland, so the numbers are the order (bar, Mission, swipes). When that is not safe
-- (one of them is on another screen or in view, or holds tiled windows) the space goes after the last one.
local function room_after(from)
    local free = free_id_after(from)
    if free == from + 1 then return free end
    local home, byid = nil, {}
    for _, ws in ipairs(hl.get_workspaces()) do if ws.id then byid[ws.id] = ws end end
    home = byid[from] and byid[from].monitor and byid[from].monitor.name
    local shown = {}
    for _, m in ipairs(hl.get_monitors() or {}) do if m.active_workspace then shown[m.active_workspace.id] = true end end
    for id = from + 1, free - 1 do
        local ws = byid[id]
        if shown[id] or not ws.monitor or ws.monitor.name ~= home then return free end
        for _, w in ipairs(hl.get_workspace_windows(id) or {}) do
            if w.mapped and not w.floating and not is_fs(w) then return free end
        end
    end
    local map, all, names = {}, {}, {}
    for id = free - 1, from + 1, -1 do
        local name = byid[id].name
        for _, w in ipairs(hl.get_workspace_windows(id) or {}) do
            hl.dispatch(hl.dsp.window.move({ workspace = id + 1, follow = false, window = "address:" .. w.address }))
        end
        local rule = MC_RULES and MC_RULES[id]     -- an empty desktop that Mission keeps
        if rule then
            MC_RULES[id + 1] = hl.workspace_rule({ workspace = tostring(id + 1), persistent = true, monitor = home })
            rule:set_enabled(false)
            MC_RULES[id] = nil
        end
        for _, s in pairs(spaces) do
            if s.origin == id then s.origin = id + 1 end
            if s.space == id then s.space = id + 1 end
        end
        if name and name ~= tostring(id) and not (NXNAMES and NXNAMES.list[id]) then names[id + 1] = name end
        map[id] = id + 1
        all[#all + 1] = id
    end
    all[#all + 1] = free
    if NXNAMES and NXNAMES.move then NXNAMES.move(map, all) end
    if NXSESSION and NXSESSION.renumber then NXSESSION.renumber(map) end
    for id, name in pairs(names) do          -- a full-screen app's own name goes along
        if hl.get_workspace(id) then hl.dispatch(hl.dsp.workspace.rename({ workspace = id, name = name })) end
    end
    return from + 1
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
    if n:find("^steam_app_") and (w.title or "") ~= "" then return w.title end    -- the class of a Steam game is only a number
    n = n:match("([^%.]+)$") or n          -- org.gnome.Nautilus -> Nautilus
    return n:sub(1, 1):upper() .. n:sub(2)
end

-- the app is gone from its space but another window is still there: an ordinary desktop, without the app's name
local function plain_name(id, addr)
    if others_on(id, addr) then
        hl.dispatch(hl.dsp.workspace.rename({ workspace = id, name = NXNAMES and NXNAMES.list[id] or tostring(id) }))
    end
end

-- to the front with the keyboard; an open dialog came along behind it and stands for it
local function front(addr)
    if NXWM and NXWM.focus then NXWM.focus(addr) else hl.dispatch(hl.dsp.focus({ window = "address:" .. addr })) end
end

-- A tile that opens on a full-screen space ends the full screen there. It goes home with the window, else it is left alone on a
-- desktop nobody looks at. So does the window with the keys (`keys`) when it was opened there. Returns that one's address.
local function bring_guests(s, keys)
    local mine
    for _, a in ipairs(s.guests or {}) do
        local g = hl.get_window("address:" .. a)
        if g and g.mapped and g.workspace and g.workspace.id == s.space and (not g.floating or a == keys) then
            hl.dispatch(hl.dsp.window.move({ workspace = s.origin, follow = false, window = "address:" .. a }))
            if a == keys then mine = a end
        end
    end
    return mine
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
        local here = hl.get_active_workspace()
        local looking = here and here.id == ws.id     -- the user may have gone to another desktop meanwhile
        local quiet = NXSESSION and NXSESSION.quiet
        if quiet and quiet[addr] then quiet[addr] = nil; looking = false end   -- put back after a restart, nobody asked for it now
        if others_on(ws.id, addr) and on_user_monitor(ws.id) then
            s.inplace = false
            s.space = room_after(ws.id)
            local target = "address:" .. addr
            unseen(function()
                s.tiles = arrange.out(w, function()
                    hl.dispatch(hl.dsp.window.move({ workspace = s.space, follow = false, window = target }))
                end)
                hl.dispatch(hl.dsp.workspace.rename({ workspace = s.space, name = app_name(w) }))
                if looking then
                    hl.dispatch(hl.dsp.focus({ workspace = s.space }))
                    front(addr)
                elseif NXWM and NXWM.raise_modals then NXWM.raise_modals(hl.get_window(target)) end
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
        local keys = looking and hl.get_active_window()
        keys = keys and keys.address
        -- Hyprland has already restored the pre-fullscreen floating geometry; keep it across the move
        local x, y, ww, hh = w.at.x, w.at.y, w.size.x, w.size.y
        local placed = false
        if s.tiles and not w.floating and (looking or here and here.id == s.origin) then
            local before = not looking and hl.get_active_window()
            unseen(function()
                if looking then hl.dispatch(hl.dsp.focus({ workspace = s.origin, on_current_monitor = true })) end
                placed = arrange.back(w, s.tiles, s.origin)
                if before then front(before.address) end
            end)
        end
        if not placed then hl.dispatch(hl.dsp.window.move({ workspace = s.origin, follow = false, window = target })) end
        if w.floating and (w.fullscreen or 0) == 0 then
            hl.dispatch(hl.dsp.window.move({ x = x, y = y, window = target }))
            hl.dispatch(hl.dsp.window.resize({ x = ww, y = hh, window = target }))
        end
        if looking then
            -- the desktop comes to this screen even if it was moved to another one meanwhile
            unseen(function()
                hl.dispatch(hl.dsp.focus({ workspace = s.origin, on_current_monitor = true }))
                front(addr)
                local guest = bring_guests(s, keys)
                if guest then front(guest) end
            end)
        else bring_guests(s) end
        plain_name(s.space, addr)
    end
end

local function schedule(addr)
    if timers[addr] then timers[addr]:set_enabled(false) end
    -- in: first grow in place, then move over unseen. Out: back to its desktop at once, it shrinks there
    local w = hl.get_window("address:" .. addr)
    local wait = (is_fs(w) and not spaces[addr]) and GROW_MS * math.max(NX_ANIM_SCALE or 1, 0.25) or 1
    timers[addr] = hl.timer(function()
        timers[addr] = nil
        reconcile(addr)
    end, { timeout = math.floor(wait), type = "oneshot" })
end

hl.on("window.fullscreen", function(w)
    if not w then return end
    schedule(w.address)
end)

-- A game often covers the screen with a plain window instead of asking for full screen. It gets full screen, and with it
-- a space of its own. Its launcher, a small window of the same class, stays where it is.
-- Rules by class, tag and content after cachyos-hypr-noctalia (windowrules.lua).
hl.window_rule({ name = "nexus-game-size", match = { class = "^(steam_app_.*|gamescope)$" }, size = { "window_w", "window_h" } })   -- not cut to the work area (custom/rules.lua)
local function is_game(w)
    local c = w.class or ""
    return c:find("^steam_app_") or c == "gamescope" or w.content_type == "game" or (w.xdg_tag or ""):find("game", 1, true)
end
local function covers(w)
    local m = w.monitor
    if not m or not m.width then return false end
    local k = (m.scale or 1) > 0 and m.scale or 1
    return w.size.x >= m.width / k * 0.95 and w.size.y >= m.height / k * 0.95
end
local function game(addr)      -- true: done, do not look again
    local w = hl.get_window("address:" .. addr)
    if not w or not w.mapped or not is_game(w) or (w.fullscreen or 0) ~= 0 then return true end
    local ws = w.workspace
    if not ws or ws.special or not covers(w) then return false end
    hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen", action = "set", window = "address:" .. addr }))
    return true
end

-- apps that start fullscreen (mpv --fs, games)
hl.on("window.open", function(w)
    if not w then return end
    schedule(w.address)
    if is_game(w) then
        local a = w.address
        hl.timer(function()    -- Wine opens a game small and lets it grow
            if not game(a) then hl.timer(function() game(a) end, { timeout = 2500, type = "oneshot" }) end
        end, { timeout = 1, type = "oneshot" })    -- before custom/cascade.lua fits it below the bar
    end
    for a, s in pairs(spaces) do
        if a ~= w.address and not s.inplace and w.workspace and w.workspace.id == s.space then
            s.guests = s.guests or {}
            s.guests[#s.guests + 1] = w.address
        end
    end
end)

hl.on("window.close", function(w)
    if not w then return end
    local s = spaces[w.address]
    if not s then return end
    spaces[w.address] = nil
    save()
    if s.inplace then return end
    plain_name(s.space, w.address)
    local here = hl.get_active_workspace()
    if here and here.id == s.space and not others_on(s.space, w.address) then
        hl.dispatch(hl.dsp.focus({ workspace = s.origin, on_current_monitor = true }))
    end
end)

-- minimised: its empty space goes, the view returns to the desktop it came from
hl.on("window.move_to_workspace", function(w)
    local s = w and spaces[w.address]
    if not s or not w.workspace or w.workspace.name ~= "special:minimized" then return end
    local addr = w.address
    spaces[addr] = nil
    save()
    if s.inplace then return end
    -- a moment later: Hyprland is still in the middle of moving the window
    leaving[addr] = hl.timer(function()
        leaving[addr] = nil
        plain_name(s.space, addr)
        local here = hl.get_active_workspace()
        if here and here.id == s.space and not others_on(s.space, addr) then
            hl.dispatch(hl.dsp.focus({ workspace = s.origin, on_current_monitor = true }))
        end
    end, { timeout = 1, type = "oneshot" })
end)

-- the desktop a full-screen window came from (session.lua)
function NXSPACES_ORIGIN(addr) return spaces[addr] and spaces[addr].origin end

-- Mission Control gave desktops other numbers (map: old -> new)
function NXSPACES_MOVE(map)
    local apps = {}
    for a, s in pairs(spaces) do
        s.origin = map[s.origin] or s.origin
        s.space = map[s.space] or s.space
        if not s.inplace then apps[s.space] = hl.get_window("address:" .. a) end
    end
    save()
    for _, id in pairs(map) do          -- the windows moved, the names of the desktops did not
        local ws = hl.get_workspace(id)
        local name = NXNAMES and NXNAMES.list[id] or apps[id] and app_name(apps[id]) or tostring(id)
        if ws and ws.name ~= name then hl.dispatch(hl.dsp.workspace.rename({ workspace = id, name = name })) end
    end
    if NXSESSION and NXSESSION.renumber then NXSESSION.renumber(map) end
end

load()
