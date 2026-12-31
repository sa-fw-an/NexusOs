-- Touchpad gestures (Settings > Gestures).  Loaded from custom/mission.lua at login and by settings-ui.lua when a
-- running session does not have it yet. All of it runs inside Hyprland's own gestures: no process, nothing at rest.
--
--   NXG.apply({ slots = { ["3:left"] = "desktop", ["super+4:up"] = "volume", ... }, cmds = { ["3:in"] = "kitty" },
--               ends = "new" | "stop", distance = 450, flick = 0.5, invert = true, follow = true })
-- A slot is [super+]<fingers>:<left|right|up|down|in|out|any>. in = the fingers close, out = they open,
-- any = every direction (move, resize). NXG.DEFAULTS is what a new user has.
NXG = NXG or {}
NXG.set = NXG.set or {}          -- what is registered now: list of { fingers, direction, mods }
local HOMEDIR = os.getenv("HOME")
local raw = NX and NX.raw and NX.raw.gesture or hl.gesture

NXG.DEFAULTS = {
    slots = {
        ["3:left"] = "desktop", ["3:right"] = "desktop",
        ["4:left"] = "desktop", ["4:right"] = "desktop",
        ["3:up"] = "mission", ["3:down"] = "appwindows",
        ["4:up"] = "mission", ["4:down"] = "showdesktop",
        ["4:in"] = "apps", ["4:out"] = "showdesktop",
    },
    ends = "new", distance = 450, flick = 0.5, invert = true, follow = true,
}

-- ---------------------------------------------------------------- actions

local function d(x) hl.dispatch(x) end
local function global(name) return function() d(hl.dsp.global(name)) end end
local function run(cmd) return function() d(hl.dsp.exec_cmd(cmd)) end end
-- like the media keys: the player the bar shows, not the one playerctl picks
local function media(what) return run("bash ~/.config/quickshell/nexus/scripts/media/key.sh " .. what) end
local function keys(mods, key) return function() d(hl.dsp.send_shortcut({ mods = mods, key = key })) end end
local function full(mode) return function() d(hl.dsp.window.fullscreen({ mode = mode, action = "toggle" })) end end
local function desktop(by)
    return function()
        if NXDESK and NXDESK.leave and NXDESK.leave() then return end
        local to = NXG.neighbour(by)
        if to then d(hl.dsp.focus({ workspace = to }))
        elseif by > 0 and not (NXG.now and NXG.now.ends == "stop") then NXG.step(by) end      -- "New desktop at the end"
    end
end

-- the desktop before (-1) or after (1) this one on this screen, or nil at the end
function NXG.neighbour(by)
    local here, mon = hl.get_active_workspace(), hl.get_active_monitor()
    if not here or not mon then return nil end
    local best
    for _, ws in ipairs(hl.get_workspaces() or {}) do
        if not ws.special and ws.id and ws.id > 0 and ws.monitor and ws.monitor.name == mon.name
            and (ws.id - here.id) * by > 0 and (not best or (best - ws.id) * by > 0) then best = ws.id end
    end
    return best
end

-- One desktop back (-1) or on (1), also to an empty one (SUPER+scroll, the wheel over the bar's desktops). A desktop of
-- another screen is passed over: going to it from here would swap it with this one.
function NXG.step(by)
    if NXDESK and NXDESK.leave and NXDESK.leave() then return end
    local here, mon = hl.get_active_workspace(), hl.get_active_monitor()
    if not here or not mon or here.id < 1 then return end
    local on, other = {}, {}
    for _, m in ipairs(hl.get_monitors() or {}) do on[m.name] = m.name ~= mon.name end
    for _, ws in ipairs(hl.get_workspaces() or {}) do
        if ws.monitor and on[ws.monitor.name] then other[ws.id] = true end
    end
    local id = here.id + by
    while other[id] do id = id + by end
    if id > 0 then d(hl.dsp.focus({ workspace = id, on_current_monitor = true })) end
end

-- the next window of this desktop, in a fixed order, so that swiping goes through all of them
function NXG.window(by)
    local ws, act = hl.get_active_workspace(), hl.get_active_window()
    if not ws then return end
    local list = {}
    for _, w in ipairs(hl.get_workspace_windows(ws.id) or {}) do if w.mapped then list[#list + 1] = w.address end end
    if #list < 2 then return end
    table.sort(list)
    local at = 1
    for i, a in ipairs(list) do if act and a == act.address then at = i end end
    for i = 1, #list - 1 do      -- one with an open dialog takes no keys: on to the next, else it would end here
        local a = list[(at - 1 + by * i) % #list + 1]
        d(hl.dsp.focus({ window = "address:" .. a }))
        local now = hl.get_active_window()
        if now and now.address == a then
            d(hl.dsp.window.alter_zorder({ mode = "top", window = "address:" .. a }))
            return
        end
    end
end

NXG.ACTIONS = {
    desktop_prev = desktop(-1), desktop_next = desktop(1),
    mission = function() d(hl.dsp.event("mc:toggle")) end,
    appwindows = function() d(hl.dsp.event("mc:app")) end,
    showdesktop = function() if NXDESK then NXDESK.toggle() end end,
    desktop_show = function() if NXDESK then NXDESK.show() end end,
    desktop_leave = function() if NXDESK then NXDESK.leave() end end,
    apps = global("spotlight:apps"), search = global("spotlight:toggle"),
    dashboard = global("quickshell:sidebarLeftToggle"), notifications = global("quickshell:sidebarRightToggle"),
    window_next = function() NXG.window(1) end, window_prev = function() NXG.window(-1) end,
    minimise = function() if NXMIN then NXMIN.minimize() end end,
    maximise = full("maximized"), fullscreen = full("fullscreen"),
    close = function() d(hl.dsp.window.close()) end,
    back = keys("ALT", "Left"), forward = keys("ALT", "Right"),
    play = media("play-pause"), next = media("next"), previous = media("previous"),
    mute = run("wpctl set-mute @DEFAULT_SINK@ toggle"),
    screenshot = global("quickshell:regionScreenshot"),
    screenshot_full = run("CAPTURE_NOWAIT=1 bash ~/.config/quickshell/nexus/modules/ii/captureBar/capture.sh shot screen folder 0"),
    zoom_in = function() NXG.zoom(1.5) end, zoom_out = function() NXG.zoom(1 / 1.5) end,
}
function NXG.zoom(by)
    local z = (tonumber(hl.get_config("cursor.zoom_factor")) or 1) * by
    hl.config({ cursor = { zoom_factor = math.max(1, math.min(4, z)) } })
end

-- changes in steps while the fingers move: { up or right, down or left }
local STEPS = {
    volume = { "bash ~/.config/quickshell/nexus/scripts/media/volume.sh up 2 1.5", "bash ~/.config/quickshell/nexus/scripts/media/volume.sh down 2" },
    brightness = { "quickshell:brightnessIncrease", "quickshell:brightnessDecrease" },
}
local function step(id, up)
    local s = STEPS[id][up and 1 or 2]
    if id == "volume" then run(s)() else d(hl.dsp.global(s)) end
end

-- Hyprland runs gestures on the lock screen too, so ask first (a short process, only when a gesture is finished).
function NXG.go(id, slot)
    local fn = NXG.ACTIONS[id]
    if id == "cmd" then
        local cmd = NXG.now and NXG.now.cmds and NXG.now.cmds[slot]
        if cmd and cmd ~= "" then fn = run(cmd) end
    end
    if not fn then return end
    local ok, why = pcall(fn)
    if not ok then print("[gestures] " .. tostring(id) .. ": " .. tostring(why)) end
    return ok, why
end
local function guarded(id, slot)
    if not id:match("^[%w_]+$") then return end
    d(hl.dsp.exec_cmd("hyprctl -j locked | grep -q '\"locked\": false' && hyprctl eval 'NXG.go(\"" .. id .. "\", \"" .. slot .. "\")'"))
end

-- ---------------------------------------------------------------- gestures

local NAME = { ["in"] = "pinchout", out = "pinchin" }   -- Hyprland names the zoom, not the fingers
local AXIS = { left = "horizontal", right = "horizontal", up = "vertical", down = "vertical" }

-- "try it here" in Settings: every gesture says what was recognised instead of doing it. Ends by itself after 20 s.
NXG.trying = false
local tryTimer = nil
function NXG.try(on)
    if tryTimer then tryTimer:set_enabled(false) end
    on = on == true
    if on then tryTimer = hl.timer(function() NXG.try(false) end, { timeout = 20000, type = "oneshot" }) end
    if on ~= NXG.trying then
        NXG.trying = on
        NXG.apply(NXG.now)
    end
end
local function say(slot, ok) d(hl.dsp.event("nxg:" .. slot .. "|" .. (ok and "1" or "0"))) end

-- Distances are in tenths of a millimetre of the fingers' way. The libinput of NexusOS (src/nexus-libinput) reports
-- swipes like that; any other multiplies them by the pointer speed as well (its touchpad profile), which is undone here.
local function pointer_gain()
    local f = io.open("/usr/share/libinput/99-nexus-touchpad.quirks")
    if f then f:close() return 1 end
    f = io.open(HOMEDIR .. "/.config/hypr/custom/settings-ui.lua")
    local saved = f and f:read("a") or ""
    if f then f:close() end
    local speed = tonumber(saved:match('"touchpad":{[^}]*"sensitivity":(-?[%d.]+)')) or 0
    return 0.95 * (math.max(-1, math.min(1, speed)) + 1) ^ 2.38 + 0.05
end
NXG.gain = NXG.gain or 1

-- how far the fingers have to go for an action
local function distance() return (NXG.now.distance or 450) * NXG.gain end
local function need(id) return distance() * (id == "close" and 0.36 or 0.16) end

local function one_shot(slot, dir, id)
    local x, y, scale, back
    local function far()
        if dir == "in" then return scale < 0.8 end
        if dir == "out" then return scale > 1.25 end
        local v = AXIS[dir] == "horizontal" and x or y
        if dir == "left" or dir == "up" then v = -v end
        return v >= need(id) and back < need(id) * 0.3
    end
    return {
        far = far,
        start = function() x, y, scale, back = 0, 0, 1, 0 end,
        update = function(e)
            if e.scale then scale = e.scale return end
            if not e.delta then return end
            x, y = x + e.delta.x, y + e.delta.y
            local way = AXIS[dir] == "horizontal" and e.delta.x or e.delta.y
            if dir == "left" or dir == "up" then way = -way end
            back = way < 0 and back - way or 0          -- how far it has come back again
        end,
        finish = function(e)
            local ok = far() and not e.cancelled
            if NXG.trying then return say(slot, ok) end
            if ok then guarded(id, slot) end
        end,
    }
end

local function stepper(dir, id)
    local at
    return {
        start = function() at = 0 end,
        update = function(e)
            if not e.delta then return end
            at = at + (AXIS[dir] == "horizontal" and e.delta.x or -e.delta.y)
            local unit = distance() / 23.3
            while math.abs(at) >= unit do
                local up = at > 0
                at = at - (up and unit or -unit)
                step(id, up)
            end
        end,
    }
end

local function mission_tracking()
    local ok, m = pcall(dofile, HOMEDIR .. "/.config/quickshell/mission/hypr.lua")
    return ok and m and m.tracking and m.tracking() or nil
end

-- Up = Mission Control and down = the desktop on the same fingers, one step at a time as in Windows:
-- desktop <- windows -> Mission Control. Which way it goes is known with the first movement. Mission knows
-- whether it is open: then down closes it and the desktop stays for the next swipe (mc:down, mc:desktop).
local function mission_and_desktop(slot)
    local track = mission_tracking()
    if not track then return nil end
    local way, back, y
    return {
        start = function() way, y = nil, 0 end,
        update = function(e)
            if not e.delta then return end
            if not way then
                y = y + e.delta.y
                if math.abs(y) < 6 * NXG.gain then return end      -- less than a millimetre: not a direction yet
                if y > 0 then
                    way, back = "down", one_shot(slot("down"), "down", "desktop_show")
                    track.start(e, "down")
                elseif NXDESK and NXDESK.shown() then
                    way, back = "leave", one_shot(slot("up"), "up", "desktop_leave")
                else
                    way, back = "up", nil
                    track.start(e)
                end
                if back then back.start(e) end
                e = { delta = { x = e.delta.x, y = y } }
            end
            if way ~= "leave" then track.update(e) end
            if back then back.update(e) end
        end,
        finish = function(e)
            if way == "up" then track.finish(e)
            elseif way == "leave" then back.finish(e)
            elseif way == "down" then
                track.finish(e)
                if back.far() and not e.cancelled then d(hl.dsp.event("mc:desktop")) end
            end
            way = nil
        end,
    }
end
function NXG.show_desktop() guarded("desktop_show", "down") end     -- Mission's answer to mc:desktop

local function add(fingers, direction, mods, action)
    local spec = { fingers = fingers, direction = direction, action = action }
    if mods ~= "" then spec.mods = mods end
    if not pcall(raw, spec) then return end
    NXG.set[#NXG.set + 1] = { fingers = fingers, direction = direction, mods = mods }
end

local function clear()
    for _, s in ipairs(NXG.set) do
        pcall(raw, { fingers = s.fingers, direction = s.direction, mods = s.mods ~= "" and s.mods or nil, action = "unset" })
    end
    NXG.set = {}
    -- the ones the config files made (NX.gestures, custom/settings-ui-lib.lua)
    for id in pairs(NX and NX.gestures or {}) do
        local f, dir = id:match("^(%d+):(.+)$")
        if f then pcall(raw, { fingers = tonumber(f), direction = dir, action = "unset" }) end
        NX.gestures[id] = nil
    end
end

function NXG.apply(g)
    g = g or NXG.DEFAULTS
    local slots = g.slots or {}
    clear()
    NXG.now = g
    NXG.gain = pointer_gain()
    hl.config({ gestures = {
        workspace_swipe_distance = math.floor(distance()), workspace_swipe_invert = g.invert ~= false,
        -- the built-in swipe takes the speed of the whole way, also of the way back: only the place counts there
        workspace_swipe_cancel_ratio = 0.198 - 0.15 * (g.flick or 0.5), workspace_swipe_min_speed_to_force = 0,
        workspace_swipe_create_new = g.ends ~= "stop", workspace_swipe_direction_lock = false,
    } })

    if NXG.trying then
        for _, mod in ipairs({ "", "super+" }) do
            for f = 3, 4 do
                for _, dir in ipairs({ "left", "right", "up", "down", "in", "out" }) do
                    add(f, NAME[dir] or dir, mod == "" and "" or "SUPER", one_shot(mod .. f .. ":" .. dir, dir, slots[mod .. f .. ":" .. dir]))
                end
            end
        end
        return
    end

    for _, mod in ipairs({ "", "super+" }) do
        local mods = mod == "" and "" or "SUPER"
        for f = 3, 4 do
            local function at(dir) local v = slots[mod .. f .. ":" .. dir] return v ~= "none" and v or nil end
            local slot = function(dir) return mod .. f .. ":" .. dir end
            local any = at("any")
            if any == "move" or any == "resize" then
                add(f, "swipe", mods, any)
            else
                for _, pair in ipairs({ { "left", "right" }, { "up", "down" } }) do
                    local a, b = at(pair[1]), at(pair[2])
                    local axis = AXIS[pair[1]]
                    if a and a == b and a == "desktop" and axis == "horizontal" and g.follow ~= false then
                        add(f, axis, mods, "workspace")
                    elseif a and a == b and a == "mission" and axis == "vertical" then
                        local t = mission_tracking()
                        if t then add(f, axis, mods, t) end
                    elseif a == "mission" and b == "showdesktop" and axis == "vertical" then
                        local t = mission_and_desktop(slot)
                        if t then add(f, axis, mods, t) end
                    elseif a and a == b and STEPS[a] then
                        add(f, axis, mods, stepper(pair[1], a))
                    else
                        for i, dir in ipairs(pair) do
                            local id = i == 1 and a or b
                            if id == "mission" and axis == "vertical" and mission_tracking() then
                                add(f, dir, mods, mission_tracking())
                            elseif id and STEPS[id] then
                                add(f, dir, mods, stepper(dir, id))
                            elseif id then
                                -- fingers to the left bring the desktop on the right, like the page under them
                                if id == "desktop" then id = ((dir == "left" or dir == "up") == (g.invert ~= false)) and "desktop_next" or "desktop_prev" end
                                add(f, dir, mods, one_shot(slot(dir), dir, id))
                            end
                        end
                    end
                end
            end
            for _, dir in ipairs({ "in", "out" }) do
                local id = at(dir)
                if id and not STEPS[id] then add(f, NAME[dir], mods, one_shot(slot(dir), dir, id == "desktop" and "desktop_next" or id)) end
            end
        end
    end
end
