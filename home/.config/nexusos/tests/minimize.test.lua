-- lua minimize.test.lua [custom folder] : windows that go to the Dock, to another desktop or meet a smaller screen, and who gets the keys
-- (hypr/custom: minimize, room, carry, cascade, wm), without a compositor
local DIR = arg[1] or os.getenv("HOME") .. "/.config/hypr/custom"
local bad, n = 0, 0
local function eq(what, got, want) n = n + 1; if got ~= want then bad = bad + 1; print("FAIL " .. what .. ": " .. tostring(got) .. ", not " .. tostring(want)) end end

-- one window on desktop 1 and a clock that only run(ms) moves
local function desk(pinned)
    local now, timers, desk1 = 0, {}, { id = 1, name = "1" }
    local mon = { name = "eDP-1", x = 0, y = 0, active_workspace = desk1 }
    local w = { address = "0xa", mapped = true, floating = true, pinned = pinned, fullscreen = 0, class = "app", title = "App", tags = {},
        at = { x = 10, y = 60 }, size = { x = 600, y = 400 }, workspace = desk1, monitor = mon }
    local function none() return function() end end
    local dsp = { event = none, focus = none, workspace = { toggle_special = none }, window = { alter_zorder = none } }
    function dsp.window.tag(o) return function()
        local t = o.tag:sub(2)
        for i = #w.tags, 1, -1 do if w.tags[i] == t then table.remove(w.tags, i) end end
        if o.tag:sub(1, 1) == "+" then w.tags[#w.tags + 1] = t end
    end end
    function dsp.window.pin(o) return function() w.pinned = o.action == "enable" end end
    function dsp.window.move(o) return function() w.workspace = o.workspace == 1 and desk1 or { id = -99, name = o.workspace, special = true } end end
    hl = { dsp = dsp, plugin = { load = none() }, dispatch = function(f) f() end, on = none(), window_rule = none(), config = none(), version = function() return "0.57.2" end,
        bind = function() return { set_enabled = none() } end, get_config = function(k) return k == "animations.enabled" and true or 0 end,
        get_window = function() return w end, get_active_window = function() return w end, get_active_monitor = function() return mon end, get_active_workspace = function() return desk1 end,
        timer = function(f, o) local t = { at = now + o.timeout, f = f, on = true }; function t:set_enabled(v) self.on = v end; timers[#timers + 1] = t; return t end }
    NXMIN, NXCARRY, NXDESK = nil, nil, nil
    package.path = DIR .. "/../?.lua;" .. package.path
    package.loaded["custom.still"] = function(f) return f() end
    dofile(DIR .. "/minimize.lua")
    return w, function(ms)
        local stop = now + ms
        while true do
            local k
            for i, t in ipairs(timers) do if t.on and t.at <= stop and (not k or t.at < timers[k].at) then k = i end end
            if not k then break end
            local t = table.remove(timers, k); now = t.at; t.f()
        end
        now = stop
    end
end
local function unseen(w) for _, t in ipairs(w.tags) do if t == "nx-hid" then return true end end return false end

for _, pinned in ipairs({ true, false }) do
    local w, run = desk(pinned)
    NXMIN.minimize("0xa"); run(1000)
    eq("minimized", w.workspace.name, "special:minimized"); eq("not pinned in the Dock", w.pinned, false)
    NXMIN.restore("0xa"); run(1000)
    eq("back on the desktop", w.workspace.id, 1); eq("on all desktops as before", w.pinned, pinned); eq("seen", unseen(w), false)
end
do  -- Mission Control moves the window by itself
    local w, run = desk(true)
    NXMIN.minimize("0xa"); run(1000); hl.dsp.window.move({ workspace = 1 })(); NXMIN.repin("0xa"); run(1000)
    eq("back through Mission Control", w.pinned, true)
end
do  -- pinned by carry.lua only while the desktop slides
    local w, run = desk(true)
    NXCARRY = { holds = function() return true end }
    NXMIN.minimize("0xa"); run(1000); NXMIN.restore("0xa"); run(1000)
    eq("carried, minimized, back", w.pinned, false)
end
do  -- nobody answers the announcement
    local w, run = desk(false)
    NXMIN.minimize("0xa"); run(1000)
    NXMIN.restore("0xa"); run(100); NXMIN.restore("0xa"); run(2000)
    eq("asked for twice: seen", unseen(w), false); eq("asked for twice: on the desktop", w.workspace.id, 1)
end
do
    local w, run = desk(false)
    NXMIN.minimize("0xa"); run(100); NXMIN.restore("0xa"); run(2000)
    eq("changed your mind", w.workspace.id, 1); eq("changed your mind: seen", unseen(w), false)
    NXMIN.minimize("0xa"); run(1000); NXMIN.restore("0xa"); run(100); NXMIN.minimize("0xa"); run(2000)
    eq("turned round on the way back", w.workspace.name, "special:minimized")
end
-- several screens and windows; events and timers run by hand
local function world(load)
    local W = { mons = {}, wins = {}, on = {}, timers = {}, sent = {}, conf = { ["plugin.hyprbars.bar_height"] = 48, ["misc.focus_on_activate"] = true, ["animations.enabled"] = true }, p = { x = 5, y = 5 } }
    local function find(sel) for _, w in ipairs(W.wins) do if "address:" .. w.address == sel then return w end end end
    function W.mon(name, x, w, h, scale, transform)
        local m = W.mons[name] or { name = name, y = 0 }
        m.x, m.width, m.height, m.scale, m.transform, m.reserved = x, w, h, scale or 1, transform or 0, { left = 0, right = 0, top = 40, bottom = 0 }
        m.active_workspace = m.active_workspace or { id = #W.mons + 1, name = tostring(#W.mons + 1), monitor = m }
        if not W.mons[name] then W.mons[name] = m; W.mons[#W.mons + 1] = m end
        return m
    end
    function W.win(a, m, x, y, w, h)
        local v = { address = a, mapped = true, floating = true, fullscreen = 0, class = "app", title = "", tags = {}, pid = 7, at = { x = x, y = y }, size = { x = w, y = h }, monitor = m, workspace = m.active_workspace }
        W.wins[#W.wins + 1] = v; return v
    end
    function W.tell(ev, ...) for _, f in ipairs(W.on[ev] or {}) do f(...) end end
    function W.run() local l = W.timers; W.timers = {}; for _, t in ipairs(l) do if t.on then t.f() end if t.again then table.insert(W.timers, t) end end end
    local none = function() return function() end end
    hl = setmetatable({ plugin = { hyprbars = {} }, version = function() return "0.57.2" end, dispatch = function(f) f() end, on = function(e, f) W.on[e] = W.on[e] or {}; table.insert(W.on[e], f) end,
        timer = function(f, o) local t = { f = f, on = true, again = o.type == "repeat" }; function t:set_enabled(v) self.on = v end; table.insert(W.timers, t); return t end,
        get_config = function(k) return W.conf[k] end, config = function(c) if c.misc and c.misc.focus_on_activate ~= nil then W.conf["misc.focus_on_activate"] = c.misc.focus_on_activate end end,
        get_window = find, get_windows = function() return W.wins end, get_active_window = function() return W.active end, get_monitors = function() return W.mons end, get_cursor_pos = function() return W.p end,
        get_active_monitor = function() return W.mons[1] end, get_active_workspace = function() return W.mons[1].active_workspace end, get_layers = function() return {} end,
        get_workspaces = function() local l = {}; for i, m in ipairs(W.mons) do l[i] = m.active_workspace end return l end,
        get_workspace = function(id) for _, m in ipairs(W.mons) do if m.active_workspace.id == id then return m.active_workspace end end end,
        get_workspace_windows = function(id) local l = {}; for _, w in ipairs(W.wins) do if w.workspace.id == id then l[#l + 1] = w end end return l end,
        dsp = { event = function(t) return function() W.sent[#W.sent + 1] = t end end, exec_cmd = none, focus = none, window = { alter_zorder = none, tag = none, pin = none, fullscreen = none,
            float = function(o) return function() find(o.window).floating = o.action == "enable" end end,
            resize = function(o) return function() find(o.window).size = { x = o.x, y = o.y } end end,
            move = function(o) return function()
                local w = find(o.window)
                if o.x then w.at = { x = o.x, y = o.y } return end
                for _, m in ipairs(W.mons) do if m.active_workspace.id == o.workspace then
                    w.at = { x = w.at.x - w.monitor.x + m.x, y = w.at.y }; w.monitor, w.workspace = m, m.active_workspace
                end end
            end end } } }, { __index = function() return function() return { set_enabled = function() end } end end })
    for k in pairs(package.loaded) do if k:find("^custom") then package.loaded[k] = nil end end
    package.path = DIR .. "/../?.lua;" .. package.path
    package.loaded["custom.still"], package.loaded["custom.wheel"] = function(f) return f() end, true
    NXWM, NXCARRY, NXMIN, NXTILE = nil, nil, nil, nil
    load(W)
    return W
end
local function box(w) return w.at.x .. "," .. w.at.y .. " " .. w.size.x .. "x" .. w.size.y end
local function screens(W) W.mon("a", 0, 1920, 1080) end

for _, c in ipairs({ { "scale 1.25", 1920, 1080, 1.25, 0, "100,164 900x700", "836,100 700x500" }, { "1280x800", 1280, 800, 1, 0, "100,100 900x700", "580,100 700x500" },
    { "upright", 1920, 1080, 1, 1, "100,360 900x700", "380,100 700x500" } }) do
    local W = world(function(W) screens(W); require("custom.room") end)
    local a, b, half = W.win("1", W.mons.a, 100, 360, 900, 700), W.win("2", W.mons.a, 1210, 100, 700, 500), W.win("3", W.mons.a, 1500, 900, 700, 500)
    local big = W.win("4", W.mons.a, 100, 360, 900, 700); big.fullscreen = 1
    W.mon("a", 0, c[2], c[3], c[4], c[5]); W.tell("monitor.layout_changed"); W.run()
    eq(c[1] .. ": over the lower edge", box(a), c[6]); eq(c[1] .. ": over the right edge", box(b), c[7])
    eq(c[1] .. ": put half off the screen by hand", box(half), "1500,900 700x500")
    eq(c[1] .. ": maximised", box(big), "100,360 900x700"); big.fullscreen = 0; W.tell("window.fullscreen", big); W.run()
    eq(c[1] .. ": maximised, then small again", box(big), c[6])
end
do
    local W = world(function(W) screens(W); W.mon("b", 1920, 2560, 1440); require("custom.room"); dofile(DIR .. "/carry.lua") end)
    local w = W.win("1", W.mons.b, 3520, 700, 900, 700)
    local ws = W.mons.b.active_workspace
    w.at.x, w.monitor, ws.monitor = 1600, W.mons.a, W.mons.a          -- what Hyprland does when screen b is unplugged
    W.tell("workspace.move_to_monitor", ws, W.mons.a); W.run()
    eq("the screen is unplugged", box(w), "1020,380 900x700")
    W.mon("c", 4480, 1280, 720); W.tell("monitor.layout_changed"); W.run()
    local v = W.win("2", W.mons.a, 1000, 420, 900, 600); W.active = v
    NXCARRY.send(W.mons.c.active_workspace.id); eq("sent to a desktop on a smaller screen", box(v), "4860,120 900x600"); eq("the bar is told", #W.sent, 1)
    local p = W.win("3", W.mons.a, 10, 100, 300, 300); p.pinned = true; W.active = p
    NXCARRY.send(W.mons.c.active_workspace.id); eq("on all desktops: it stays", p.monitor.name, "a"); eq("and nobody is told it went", #W.sent, 1)
end
for _, c in ipairs({ { "as high as the screen", 900, 990 }, { "as wide as the screen", 1860, 600 } }) do
    local W = world(function(W) screens(W); dofile(DIR .. "/cascade.lua") end)
    local seen, twice = {}, 0
    for i = 1, 5 do
        local w = W.win(tostring(i), W.mons.a, (1920 - c[2]) // 2, 90, c[2], c[3])
        W.tell("window.open", w); W.run()
        if seen[box(w)] then twice = twice + 1 end; seen[box(w)] = true
    end
    eq("five windows " .. c[1] .. ": exactly on another", twice, 0)
end
do  -- tiled, the screen gets a scale, floating again
    local W = world(function(W) screens(W); require("custom.room"); dofile(DIR .. "/wm.lua") end)
    local w = W.win("1", W.mons.a, 900, 350, 900, 700)
    NXWM.float_tile(w); W.mon("a", 0, 1920, 1080, 1.25); W.tell("monitor.layout_changed"); W.run(); NXWM.float_tile(w)
    eq("tiled and back on a screen that got smaller", box(w), "636,164 900x700")
end
do  -- Hyprland tells of the request first and reads the setting afterwards
    local W = world(function(W) screens(W); dofile(DIR .. "/wm.lua") end)
    local w = W.win("1", W.mons.a, 0, 88, 500, 500)
    local function push() W.tell("window.urgent", w); local v = W.conf["misc.focus_on_activate"]; W.conf["misc.focus_on_activate"] = true; return v end
    local function key(k) W.tell("input.keyboard.key", k, 0, 1); W.tell("input.keyboard.key", k, 0, 0) end
    eq("nobody types", push(), true)
    key(38); key(50); eq("in the middle of a word", push(), false)
    key(36); eq("after Enter", push(), true)
    key(38); key(37); eq("after a shortcut", push(), true)
    key(38); W.p = { x = 90, y = 9 }; eq("the pointer was moved", push(), true)
    key(38); W.run(); W.run(); eq("a while after the last key", push(), true)
    key(38); W.tell("window.urgent", w); W.run(); eq("the setting is back", W.conf["misc.focus_on_activate"], true)
end
do  -- ALT+Tab (quickshell/mission/hypr.lua): Hyprland tells of a key before it hands it on
    local mons, wins, on, timers, down, focus, sent, submap, binds, layer = {}, {}, {}, {}, {}, nil, {}, "", {}, false
    local here = { id = 1, name = "1" }
    local function win(a, hist, class, ws) wins[#wins + 1] = { address = a, focus_history_id = hist, class = class, mapped = true, workspace = ws or here, at = { x = 0, y = 0 }, size = { x = 9, y = 9 } } end
    local function find(sel) for _, w in ipairs(wins) do if "address:" .. w.address == sel then return w end end end
    local none = function() return function() end end
    hl = { get_window = find, get_windows = function() return wins end, get_active_window = function() return find("address:" .. tostring(focus)) end, get_active_workspace = function() return here end,
        get_layers = function() return { { namespace = "bar", mapped = true, keyboard_interactivity = 0 }, { namespace = "quickshell:overlay", mapped = true, keyboard_interactivity = 2 }, { namespace = "spotlight", mapped = layer, keyboard_interactivity = 1 } } end, get_current_submap = function() return submap end,
        get_cursor_pos = function() return { x = 1, y = 1 } end, get_config = function() end, config = function() end, on = function(e, f) on[e] = f end, dispatch = function(f) f() end,
        is_key_down = function(k) return down[k] == true end, define_submap = function(n, f) submap = n; f(); submap = "" end,
        bind = function(k, f) binds[submap .. "/" .. k] = f end,
        timer = function(f) local t = { f = f, on = true }; function t:set_enabled(v) self.on = v end; timers[#timers + 1] = t; return t end,
        dsp = { event = function(t) return function() sent[#sent + 1] = t:gsub("^mc:switch:", "") end end, submap = function(n) return function() submap = n == "reset" and "" or n end end,
            focus = function(o) return function() if not layer then focus = o.window:sub(9) end end end,        -- refused while a panel has the keyboard
            window = { bring_to_top = none, tag = none, move = function(o) return function() find(o.window).workspace = here end end } } }
    NXDESK, MC_SWITCH = nil, nil
    NXMIN = { coming = {}, restore = function(a) NXMIN.coming[a] = "hidden" end }        -- the focus follows 30 ms later
    dofile(DIR .. "/../../quickshell/mission/hypr.lua").switcher()
    local dock = { name = "special:minimized" }        -- Hyprland gives a special workspace no number here
    win("a", 0, "x"); win("b", 1, "y"); win("c", 2, "x", { id = 2, name = "2" }); win("d", 3, "y", dock)
    local function press(k) binds[submap .. "/" .. k]() end
    local function key(code, state) on["input.keyboard.key"](code, 0, state) end
    local function run() for _, t in ipairs(timers) do if t.on then t.f() end end end
    local function choose(f) focus, submap, down = "a", "", { Alt_L = true }; f(); key(64, 0); down = {} end
    choose(function() press("ALT + Tab") end); eq("quick tap: the focus is there before the next key", focus, "b"); eq("and the keys are free", submap, "")
    choose(function() press("ALT + Tab"); press("ALT + Tab") end); eq("one further, on another desktop", focus, "c")
    choose(function() press("ALT + SHIFT + Tab"); press("Right") end); eq("back from the first, then on: round", focus, "a")
    choose(function() press("ALT + code:49") end); eq("the same app", focus, "c")
    choose(function() press("ALT + Tab"); MC_SWITCH.at("c") end); eq("chosen with the pointer", focus, "c")
    choose(function() press("ALT + Tab"); press("Escape") end); eq("given up", focus, "a"); eq("the picture goes", sent[#sent], "cancel")
    choose(function() press("ALT + SHIFT + Tab") end); eq("from the Dock: it takes a moment", focus, "a"); key(38, 1); eq("a letter does not wait for it", focus, "d")
    wins[4].workspace, NXMIN.coming = dock, {}
    focus, down = "a", { Alt_L = true, Alt_R = true }; press("ALT + Tab"); key(108, 0); eq("the other Alt is still held", focus, "a"); down = {}; run(); eq("an Alt on another key", focus, "b"); run()
    layer = true; choose(function() press("ALT + Tab") end); eq("a panel has the keyboard", focus, "a"); eq("it is asked to close", sent[#sent - 2], "close"); layer = false; run(); eq("as soon as it is gone", focus, "b")
    sent = {}; choose(function() press("ALT + Tab") end); eq("pinned widgets are no open panel", sent[1]:sub(1, 4), "open")
    choose(function() press("ALT + Tab"); submap = "nexus-lock" end); eq("locked meanwhile: the lock keeps the keys", submap, "nexus-lock")
    submap = "mcswitch"; MC_SWITCH.cancel(); eq("loaded again meanwhile: the keys are free", submap, "")
    choose(function() press("ALT + Tab"); wins[2].address = "gone" end); eq("closed meanwhile: its neighbour", focus, "c")
    wins = {}; choose(function() press("ALT + Tab") end); eq("no window", sent[#sent], "none"); eq("no window: the keys are free", submap, "")
end
print(bad > 0 and (bad .. " of " .. n .. " failed") or ("all " .. n .. " passed"))
os.exit(bad == 0)
