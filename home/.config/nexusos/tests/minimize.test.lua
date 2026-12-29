-- lua minimize.test.lua [custom folder] : a window that goes to the Dock and comes back (hypr/custom/minimize.lua), without a compositor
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
print(bad > 0 and (bad .. " of " .. n .. " failed") or ("all " .. n .. " passed"))
os.exit(bad == 0)
