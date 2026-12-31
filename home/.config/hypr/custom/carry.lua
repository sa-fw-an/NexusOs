-- Taking a window to another desktop. Loaded from custom/keybinds.lua.
--
-- NXCARRY.carry("r+1")  you go along (SUPER+SHIFT+Page keys, SUPER+SHIFT+scroll ...). Hyprland alone takes the window off the
--   screen in one frame, slides to an empty desktop and brings the window in from the side. Here it is pinned while the
--   desktop slides: Hyprland draws a pinned window without the slide and moves it along by itself, so it stays where it is
--   and the desktops pass under it.
-- NXCARRY.send(3)       it goes alone (SUPER+ALT+number). The bar's desktop cell says where it went ("desk:sent", bar/Workspaces.qml).
--
-- Only a floating window can be pinned. Tiled, maximised, full-screen and grouped windows, and windows the user has pinned,
-- move the plain way.
local SLIDE_MS = 420      -- the slide has settled by then (animations.lua: workspaces)
local held = {}           -- address -> { desk = id, timer = } : pinned by us until the slide has settled
local ours = false

local function target(addr) return "address:" .. addr end
local function on(v) return v == true or v == 1 end
local function pin(addr, action) hl.dispatch(hl.dsp.window.pin({ action = action, window = target(addr) })) end

local function release(addr, back)
    local h = held[addr]
    if not h then return end
    h.timer:set_enabled(false)
    held[addr] = nil
    local w = hl.get_window(target(addr))
    if not w or not w.mapped then return end
    if w.pinned then pin(addr, "disable") end
    if back and w.workspace and w.workspace.id ~= h.desk then
        hl.dispatch(hl.dsp.window.move({ workspace = h.desk, follow = false, window = target(addr) }))
    end
end

local function plain(w)
    local ws = w.workspace
    return not on(hl.get_config("animations.enabled")) or not w.floating or (w.fullscreen or 0) ~= 0 or w.group
        or not ws or ws.special or (w.pinned and not held[w.address])
end

-- a dialog goes with its window, not alone
local function whole(w) return NXWM and NXWM.owner and NXWM.owner(w) or w end

NXCARRY = NXCARRY or {}
function NXCARRY.holds(addr) return held[addr] ~= nil end     -- pinned by us, not by the user

function NXCARRY.carry(where)
    local w = whole(hl.get_active_window())
    if not w or not w.mapped then return end
    local front = hl.get_active_window()
    if plain(w) or front.address ~= w.address then
        hl.dispatch(hl.dsp.window.move({ workspace = where, window = target(w.address) }))
        if NXWM and NXWM.focus then NXWM.focus(w.address) end
        return
    end
    local addr = w.address
    if held[addr] then held[addr].timer:set_enabled(false) else pin(addr, "enable") end
    ours = true
    local ok, err = pcall(function() hl.dispatch(hl.dsp.focus({ workspace = where })) end)
    ours = false
    local here = hl.get_active_workspace()
    held[addr] = { desk = here and here.id or w.workspace.id,
        timer = hl.timer(function() release(addr) end, { timeout = math.floor(SLIDE_MS * (NX_ANIM_SCALE or 1)), type = "oneshot" }) }
    if not ok then release(addr); error(err, 0) end
end

function NXCARRY.send(i)
    local w = whole(hl.get_active_window())
    if not w or not w.mapped then return end
    if held[w.address] then release(w.address) end
    if w.pinned or (w.workspace and w.workspace.id == i) then return end   -- on all desktops: it is there already
    local room = require("custom.room")
    local from = room.known(w.monitor)
    hl.dispatch(hl.dsp.window.move({ workspace = i, follow = false, window = target(w.address) }))
    w = hl.get_window(target(w.address))
    if w then room.settle(w, from) end                 -- the desktop can be on a smaller screen
    local m = hl.get_active_monitor()
    hl.dispatch(hl.dsp.event(table.concat({ "desk:sent", i, m and m.name or "", ((w.class or ""):gsub("[|%c]", "")) }, "|")))
end

-- the user goes somewhere else before the slide has settled: the pinned window came along, so back to where it was put
function NXCARRY.on_desk()
    if ours or not next(held) then return end
    local list = {}
    for addr in pairs(held) do list[#list + 1] = addr end
    hl.timer(function() for _, addr in ipairs(list) do release(addr, true) end end, { timeout = 1, type = "oneshot" })
end

if not NXCARRY.bound then
    NXCARRY.bound = true
    hl.on("workspace.active", function() return NXCARRY.on_desk() end)
    local function rebind(key, fn, text)
        pcall(hl.unbind, key)
        hl.bind(key, fn, text and { description = text } or nil)
    end
    for _, d in ipairs({ { "r-1", "Up", "Left", "up", "left" }, { "r+1", "Down", "Right", "down", "right" } }) do
        local go = function() NXCARRY.carry(d[1]) end
        rebind("SUPER + SHIFT + Page_" .. d[2], go, "Window: Send to workspace " .. d[5])
        rebind("SUPER + ALT + Page_" .. d[4], go)
        rebind("CTRL + SUPER + SHIFT + " .. d[3], go)
        rebind("SUPER + SHIFT + mouse_" .. d[4], go)
        rebind("SUPER + ALT + mouse_" .. d[4], go)
    end
    local pad = { 87, 88, 89, 83, 84, 85, 79, 80, 81, 90 }
    for i = 1, 10 do
        local go = function() NXCARRY.send(i) end
        rebind("SUPER + ALT + " .. (i % 10), go, "Window: Send to workspace " .. i)
        rebind("SUPER + ALT + code:" .. pad[i], go)
    end
end
