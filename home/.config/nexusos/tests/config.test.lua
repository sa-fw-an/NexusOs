-- A damaged file of the Hyprland config must not take the others with it; what single files of it do. Run: lua config.test.lua [folder of hyprland.lua]
local from = arg[1] or (os.getenv("HOME") .. "/.config/hypr")
local dir = os.tmpname(); os.remove(dir)
local names = { "hyprland/lib/init", "hyprland/services/init", "hyprland/env", "hyprland/execs", "hyprland/general", "hyprland/rules", "hyprland/colors", "hyprland/keybinds",
    "hyprland/shellOverrides/main", "custom/env", "custom/execs", "custom/general", "custom/rules", "custom/keybinds", "monitors" }
os.execute(("mkdir -p '%s/.config/hypr/hyprland/'{lib,services,shellOverrides} '%s/.config/hypr/custom' '%s/.config/nexusos/my'"):gsub("%%s", dir):gsub("^(.*)$", "bash -c \"%1\""))
local function write(path, text) local f = assert(io.open(dir .. path, "w")); f:write(text); f:close() end
local getenv, failed, n = os.getenv, 0, 0
os.getenv = function(k) if k == "HOME" or k == "XDG_RUNTIME_DIR" then return dir end return getenv(k) end
package.path = dir .. "/.config/hypr/?.lua;" .. dir .. "/.config/hypr/?/init.lua"
local function run(broken, text) -- which files were loaded, and what Hyprland is told
    for _, f in ipairs(names) do
        write("/.config/hypr/" .. f .. ".lua", (f:find("lib/init") and 'HOME = os.getenv("HOME")\nfunction is_file_exists(p) local f = io.open(p); if f then f:close() end return f ~= nil end\n' or "") .. ("LOADED[%q] = true\n"):format(f))
    end
    write("/.config/nexusos/my/hyprland.lua", 'LOADED["my"] = true\n')
    if broken then write(broken, text) end
    for k in pairs(package.loaded) do if k:find("^hyprland") or k:find("^custom") or k == "monitors" then package.loaded[k] = nil end end
    LOADED = {}
    return pcall(dofile, from .. "/hyprland.lua")
end
local function missing() local out = {}; for _, f in ipairs(names) do if not LOADED[f] then out[#out + 1] = f end end if not LOADED.my then out[#out + 1] = "my" end return table.concat(out, " ") end
local function ok(what, v, got) n = n + 1; if not v then failed = failed + 1; print("FAIL " .. what .. ": " .. tostring(got)) end end

local fine, err = run()
ok("all whole: every file, no error", fine and missing() == "", err or missing())
for _, case in ipairs({ { "cut off", "hl.config({\n  general = {" }, { "a mistake while it runs", "local x = nil; x.y = 1" }, { "zero bytes", ("\0"):rep(64) } }) do
    for _, f in ipairs({ "hyprland/colors", "custom/general", "custom/keybinds" }) do
        fine, err = run("/.config/hypr/" .. f .. ".lua", case[2])
        ok(f .. " " .. case[1] .. ": the others are loaded", missing() == f, missing())
        ok(f .. " " .. case[1] .. ": Hyprland is told", not fine and tostring(err):find(f:match("[^/]+$"), 1, true), err)
    end
end
fine, err = run("/.config/hypr/monitors.lua", "nonsense here")
ok("a broken monitors.lua: your own file still counts", LOADED.my and not fine, missing())
fine = run("/.config/hypr/hyprland/colors.lua", "")
ok("an empty file is no error", fine and missing() == "hyprland/colors", missing())
-- The files themselves, with a Hyprland that only takes notes: `sent` is what they told it
local open, sent, handlers, timers, W = io.open, {}, {}, {}, {}
local function dsp(path) return setmetatable({}, { __index = function(_, k) return dsp(path == "" and k or path .. "." .. k) end, __call = function(_, a) return { path, a } end }) end
local function fresh(t)
    sent, handlers, timers, W = {}, {}, {}, t or {}
    hl = setmetatable({ dsp = dsp(""), dispatch = function(x) sent[#sent + 1] = x end, on = function(e, f) local g = handlers[e]; handlers[e] = g and function(x) g(x) f(x) end or f; return { remove = function() end } end,
        timer = function(f, o) local x = { f = f, o = o, set_enabled = function() end }; timers[#timers + 1] = x; return x end, exec_cmd = function(c) sent[#sent + 1] = { "exec_cmd", c } end,
        device = function(a) sent[#sent + 1] = { "device", a } end, monitor = function(r) sent[#sent + 1] = { "monitor", r } end, bind = function(k, f) W.keys[k] = f end, unbind = function(k) W.keys[k] = nil end, get_config = function() return 0 end,
        get_window = function(a) for _, w in ipairs(W.windows or {}) do if "address:" .. w.address == a then return w end end end, get_windows = function() return W.windows end,
        get_workspace_windows = function(id) local o = {}; for _, w in ipairs(W.windows or {}) do if w.workspace.id == id then o[#o + 1] = w end end return o end },
        { __index = function(_, k) return function() return W[k] end end })
    W.keys = W.keys or {}
end
local function told(name, find) for _, x in ipairs(sent) do local a = type(x[2]) == "table" and (x[2].name or x[2].workspace) or x[2]; if x[1] == name and tostring(a):find(find, 1, true) then return true end end return false end
local function last_timer() timers[#timers].f() end
HOME, NX, NXG, NXDESK, NXNAMES = dir, nil, nil, nil, nil
package.path = from .. "/?.lua;" .. package.path
package.loaded["custom.still"] = nil
fresh()

dofile(from .. "/hyprland/lib/init.lua")
for _, c in ipairs({ { "de-latin1", "de", "" }, { "de_CH-latin1", "ch", "de_nodeadkeys" }, { "fr_CH", "ch", "fr" }, { "trq", "tr", "" }, { "slovene", "si", "" }, { "et", "ee", "" }, { "dvorak", "us", "dvorak" }, { "uk", "gb", "" }, { "nothing", "us", "" } }) do
    local list = "de-latin1 de pc105 - x\nde_CH-latin1 ch pc105 de_nodeadkeys x\nfr_CH ch pc105 fr x\ntrq tr pc105 - x\nslovene si pc105 - x\net ee pc105 - x\ndvorak us pc105 dvorak x\n"
    io.open = function(name, mode)
        local text = name == "/etc/vconsole.conf" and "KEYMAP=" .. c[1] .. "\n" or name == "/usr/share/systemd/kbd-model-map" and list
        if not text then return name ~= "/etc/default/keyboard" and open(name, mode) or nil end
        local f = io.tmpfile(); f:write(text); f:seek("set"); return f
    end
    local l, v = system_keyboard()
    io.open = open
    ok("console keymap " .. c[1], l == c[2] and v == c[3], l .. " " .. v)
end

fresh({ get_active_workspace = { id = 2 }, get_active_monitor = { name = "a" }, get_monitors = { { name = "a" } }, get_workspaces = { { id = 1, monitor = { name = "a" } }, { id = 2, monitor = { name = "a" } } } })
dofile(from .. "/custom/gestures.lua")
NXG.now = { ends = "new" }; NXG.ACTIONS.desktop_next()
ok("a swipe on from the last desktop opens an empty one", told("focus", "3"), #sent)
sent = {}; NXG.now = { ends = "stop" }; NXG.ACTIONS.desktop_next()
ok("switched off: it stays", not told("focus", "3"), #sent)
sent = {}; NXG.ACTIONS.play()
ok("a gesture for music acts on the player the bar shows", told("exec_cmd", "media/key.sh play-pause"), sent[1] and sent[1][2])

fresh({ get_cursor_pos = { x = 0, y = 0 }, get_monitor_at = { x = 0, y = 0, width = 1920, height = 1080, scale = 1 } })
dofile(from .. "/custom/settings-ui-lib.lua")
NX.hot_corner("top-left", "spotlight"); last_timer()
ok("the hot corner asks whether the screen is locked", told("exec_cmd", "locked") and not told("global", "spotlight"), sent[1] and sent[1][1])

local app = { address = "1", class = "mpv", mapped = true, floating = true, fullscreen = 2, workspace = { id = 1 }, monitor = { x = 0, y = 0 }, at = { x = 9, y = 9 }, size = { x = 500, y = 300 } }
local note = { address = "2", class = "Notes", mapped = true, floating = true, fullscreen = 0, workspace = { id = 1 }, monitor = { x = 0, y = 0 }, at = { x = 9, y = 9 }, size = { x = 500, y = 300 } }
for _, how in ipairs({ "leaves full screen", "is closed" }) do
    os.remove(dir .. "/nexus-fullscreen-spaces")
    app.fullscreen, app.workspace, note.workspace = 2, { id = 1 }, { id = 1 }
    fresh({ windows = { app, note }, get_active_workspace = { id = 1 }, get_active_monitor = { name = "a" }, get_monitors = {}, get_workspaces = { { id = 1, monitor = { name = "a" } } } })
    dofile(from .. "/custom/fullscreen.lua")
    handlers["window.fullscreen"](app); last_timer()
    ok("a full-screen app gets a desktop with its name", told("workspace.rename", "Mpv"), #sent)
    app.workspace, note.workspace, sent = { id = 2 }, { id = 2 }, {}
    if how == "is closed" then handlers["window.close"](app) else app.fullscreen = 0; handlers["window.fullscreen"](app); last_timer() end
    ok("it " .. how .. " while another window is there: that desktop is called by its number again", told("workspace.rename", "2"), #sent)
end

-- A game that covers the screen gets full screen; its launcher, and any other app of that size, do not.
local game = { address = "3", class = "steam_app_42", mapped = true, floating = true, fullscreen = 0, workspace = { id = 1 }, monitor = { x = 0, y = 0, width = 2400, height = 1350, scale = 1.25 }, at = { x = 0, y = 0 }, size = { x = 1920, y = 1080 } }
for _, c in ipairs({ { "a game", "steam_app_42", 1920, 1080, true }, { "its launcher", "steam_app_42", 800, 600, false }, { "a big editor", "code", 1920, 1080, false } }) do
    game.class, game.size = c[2], { x = c[3], y = c[4] }
    fresh({ windows = { game }, get_active_workspace = { id = 1 }, get_active_monitor = { name = "a" }, get_monitors = {}, get_workspaces = {} })
    dofile(from .. "/custom/fullscreen.lua")
    handlers["window.open"](game); last_timer()
    ok(c[1] .. (c[5] and " gets" or " does not get") .. " full screen", told("window.fullscreen", "") == c[5], #sent)
end

-- Sizes: the real rules.lua, and a small Hyprland that gives a new window its size: the last rule with a size wins, a rule
-- with the name of an earlier one takes its place
do
    local order, by, w = {}, {}, { address = "4", mapped = true, floating = true, fullscreen = 0, at = { x = 300, y = 300 }, workspace = { id = 1 } }
    local screen = { x = 0, y = 0, width = 1920, height = 1080, scale = 1, reserved = { top = 40 } }
    local STATE, OPEN = dir .. "/.local/state/nexus/window-sizes", dir .. "/nexus-window-sizes"
    local function rule(r) if not r.name then return {} end if not by[r.name] then order[#order + 1] = r.name end by[r.name] = r; return { set_enabled = function() end } end
    local function load_rules(mine)
        fresh({ windows = { w } }); order, by, NXSIZES, NXMAX, NXFLOAT = {}, {}, nil, nil, nil
        hl.window_rule, hl.plugin = rule, {}
        package.loaded["custom.sizes"], package.loaded["custom.room"] = nil, nil
        for _, m in ipairs({ "custom.wm", "custom.tiling", "custom.theme" }) do package.preload[m] = function() return {} end end
        dofile(from .. "/custom/rules.lua")
        if mine then hl.window_rule(mine) end
    end
    local function text(p, v) local neg = p:match("^negative:(.*)"); p = (neg or p):gsub("\\", "%%"); local hit = false      -- enough of a regex for these rules
        for alt in p:gsub("^%^%(?", ""):gsub("%)?%$$", ""):gmatch("[^|]+") do if v:match("^" .. alt:gsub("%.%*", ".-"):gsub("%(%[Pp%]icture.*", "[Pp]icture.-") .. "$") then hit = true end end
        if neg then return not hit end return hit end
    local function calc(e, x, y)
        e = tostring(e):gsub("window_w", x):gsub("window_h", y):gsub("monitor_w", screen.width):gsub("monitor_h", screen.height):gsub("||", " or "):gsub("&&", " and ")
        local function cond(q) -- a?b:c, from the outside in
            local d, at = 0, nil
            for i = 1, #q do local c = q:sub(i, i); if c == "(" then d = d + 1 elseif c == ")" then d = d - 1 elseif c == "?" and d == 0 then at = i; break end end
            if not at then return (q:gsub("%b()", function(g) return "(" .. cond(g:sub(2, -2)) .. ")" end)) end
            local n = 0
            for i = at + 1, #q do local c = q:sub(i, i); if c == "(" then n = n + 1 elseif c == ")" then n = n - 1 elseif c == ":" and n == 0 then return "IF(" .. cond(q:sub(1, at - 1)) .. "," .. cond(q:sub(at + 1, i - 1)) .. "," .. cond(q:sub(i + 1)) .. ")" end end
        end
        return math.floor(assert(load("return " .. cond(e), "size", "t", { min = math.min, abs = math.abs, IF = function(c, a, b) if c then return a end return b end }))())
    end
    local function open_as(class, x, y, title)
        w.class, w.title, w.fullscreen, w.monitor = class, title or "One", 0, screen
        local sx, sy = x, y
        for _, n in ipairs(order) do local r = by[n]; local m = r.match
            if r.size and (not m.class or text(m.class, class)) and (not m.title or text(m.title, w.title)) and not m.content and not m.xdg_tag and not m.xwayland then sx, sy = calc(r.size[1], x, y), calc(r.size[2], x, y) end
        end
        w.size = { x = sx, y = sy }; handlers["window.open"](w); return sx .. "x" .. sy
    end
    local function close_as(x, y, mode, at) if x then w.size = { x = x, y = y } end w.fullscreen, w.at = mode or 0, at or { x = 300, y = 300 }; handlers["window.close"](w) end
    local function is(what, got, want) ok("size: " .. what, got == want, tostring(got) .. ", not " .. want) end
    os.remove(STATE); os.remove(OPEN); load_rules()
    is("a new app gets what it asks for", open_as("Odd.App (x)", 700, 400), "700x400"); close_as(1900, 990, 1)
    is("closed maximised, nothing is kept", open_as("Odd.App (x)", 700, 400), "700x400"); close_as(960, 992, 0, { x = 0, y = 88 })
    is("closed while snapped to a half, nothing is kept", open_as("Odd.App (x)", 700, 400), "700x400"); close_as(900, 555)
    is("your size comes back", open_as("Odd.App (x)", 700, 400), "900x555"); close_as()
    load_rules(); is("also after a reload, with the rules in their real order", open_as("Odd.App (x)", 700, 400), "900x555"); close_as()
    is("the class is taken literally", open_as("OddxApp (x)", 700, 400), "700x400"); close_as()
    is("it asks for something else", open_as("Odd.App (x)", 1000, 600), "1000x600"); close_as()
    is("its picture in picture is left alone", open_as("Odd.App (x)", 700, 400, "Picture-in-Picture"), "700x400"); close_as()
    is("a window without a size of its own", open_as("Odd.App (x)", 10, 10), "1190x734"); close_as()
    is("a game keeps the whole screen", open_as("steam_app_7", 1920, 1080), "1920x1080"); close_as()
    open_as("Wide", 800, 500); close_as(1700, 900); screen = { x = 0, y = 0, width = 1280, height = 800, scale = 1, reserved = { top = 40 } }
    is("cut to a smaller screen", open_as("Wide", 800, 500), "1203x656"); close_as(1000, 600)
    is("and changed there", open_as("Wide", 800, 500), "1000x600"); close_as(); screen = { x = 0, y = 0, width = 1920, height = 1080, scale = 1, reserved = { top = 40 } }
    open_as("Late", 700, 400); load_rules(); close_as(820, 520); is("open during a reload of the config", open_as("Late", 700, 400), "820x520"); close_as()
    is("put back by hand", (function() open_as("Late", 700, 400); close_as(700, 400); return open_as("Late", 700, 400) end)(), "700x400"); close_as()
    load_rules({ name = "my-rule", match = { class = "^(Mine)$" }, size = { "500", "500" } }); open_as("Mine", 700, 400); close_as(900, 555)
    is("your own rule comes last", open_as("Mine", 700, 400), "500x500"); close_as()
    for i = 1, 70 do open_as("App" .. i, 700, 400); close_as(800 + i, 500) end
    is("many apps: the newest is known", open_as("App70", 700, 400), "870x500"); close_as(); is("many apps: the oldest gave its place away", open_as("App1", 700, 400), "700x400"); close_as()
    write("/.local/state/nexus/window-sizes", "a\tb\n\0\0\nOk\t1\t2\t3\t4\nHuge\t700\t400\t99999999999\t500\nGood\t700\t400\t800\t500\n")
    load_rules(); is("a damaged list, the good line counts", open_as("Good", 700, 400), "800x500"); close_as(); is("and a huge number does not", open_as("Huge", 700, 400), "700x400"); close_as()
    for _, m in ipairs({ "custom.wm", "custom.tiling", "custom.theme" }) do package.preload[m] = nil; package.loaded[m] = nil end
end

os.execute("mkdir -p '" .. dir .. "/.local/state/nexus/session'"); write("/.local/state/nexus/session/on", "")
app.fullscreen, app.workspace = 0, { id = 3 }
fresh({ windows = { app } }); dofile(from .. "/custom/session.lua")
ok("nothing is written before the windows are back", NXSESSION.paused == true, NXSESSION.paused)
dofile(from .. "/custom/session.lua"); NXSESSION.save()
ok("nor when the config is read again meanwhile", not open(dir .. "/.local/state/nexus/session/windows"), "written")
write("/nexus-session-back." .. (getenv("HYPRLAND_INSTANCE_SIGNATURE") or "0"), "")
dofile(from .. "/custom/session.lua"); NXSESSION.save()
local tick = timers[#timers].f
app.fullscreen, app.workspace, app.at, app.size = 2, { id = 4 }, { x = 0, y = 0 }, { x = 1920, y = 1080 }; NXSESSION.save()
local f = open(dir .. "/.local/state/nexus/session/windows"); local saved = f:read("a"); f:close()
ok("a full-screen window is remembered with its own place", saved == "mpv\t3\t9\t9\t500\t300\t1\t2\n", saved)
local function list() local g = open(dir .. "/.local/state/nexus/session/windows"); local t = g:read("a"); g:close(); return t end
W.get_active_window = app; NXSESSION.save()
ok("the one in front is marked", list() == "mpv\t3\t9\t9\t500\t300\t1\t3\n", list())
app.fullscreen, app.workspace = 1, { id = 3 }; NXSESSION.save()
ok("a maximised window keeps its normal size", list() == "mpv\t3\t9\t9\t500\t300\t1\t1\n", list())
app.fullscreen, app.at, app.size = 0, { x = 40, y = 50 }, { x = 600, y = 400 }; tick()
ok("a window that was only dragged is saved without any event", list() == "mpv\t3\t40\t50\t600\t400\t1\t0\n", list())
app.workspace = { id = -98, name = "special:minimized", special = true }; NXSESSION.save()
ok("a minimised window is kept with its desktop", list() == "mpv\t3\t40\t50\t600\t400\t1\t4\n", list())
NXSESSION.hold = os.time() + 9; W.windows = {}; tick()
ok("closing everything on the way out leaves the list alone", list() == "mpv\t3\t40\t50\t600\t400\t1\t4\n", list())

local function screen(name, desc) return { name = name, description = desc, x = 0, y = 0, width = 1920, height = 1080, scale = 1, enabled = true, physical_width = 500 } end
fresh({ get_monitors = { screen("DP-1", "Dell U27") }, get_workspaces = {}, get_monitor = screen("DP-1", "Dell U27") })
dofile(from .. "/custom/displays.lua"); NXD.read_lid = function() return false end; NXD.lid_closed = false; NXD.apply(); NXD.ready = true
for i = 1, #timers do if timers[i].o.timeout == 3000 then timers[i].f() end end
local function change(list) W.get_monitors, sent, timers = list, {}, {}; handlers["monitor.added"](); local i = 1; while timers[i] do timers[i].f(); i = i + 1 end; local c = 0; for _, x in ipairs(sent) do if x[1] == "exec_cmd" then c = c + 1 end end return c end
local c = change({ screen("DP-1", "Dell U27"), screen("DP-2", "Dell U27") })
ok("a second display of the same model: one message", c == 1, c)
c = change({ screen("DP-1", "Dell U27") })
ok("it is unplugged: no message that the other one was connected", c == 0, c)

-- a display that stays black: every try has to differ from the one before, with a longer pause each time
local good, black = screen("DP-1", "Dell U27"), screen("DP-3", "LG TV"); black.width, black.height = 0, 0
local function pauses() local l = {}; for _, t in ipairs(timers) do if t.o and t.o.timeout >= 3000 then l[#l + 1] = t end end return l end
W.get_monitor = black; W.get_monitors, sent, timers = { good, black }, {}, {}; handlers["monitor.added"]()
timers[1].f(); for i = 2, #timers do if timers[i].o.timeout == 900 then timers[i].f() end end
ok("a black display is told as one, not as 0x0", told("exec_cmd", "no picture yet") and not told("exec_cmd", "0×0"), #sent)
local modes, waits = {}, {}
for i = 1, 7 do
    local l = pauses(); if #l ~= 1 then waits[#waits + 1] = "timers " .. #l; break end
    waits[#waits + 1] = l[1].o.timeout / 1000; sent, timers = {}, {}; l[1].f()
    for _, x in ipairs(sent) do if x[1] == "monitor" then modes[#modes + 1] = x[2].output .. "=" .. x[2].mode end end
end
ok("it is tried after longer and longer pauses", table.concat(waits, " "):gsub("%.0", "") == "3 6 12 24 48 60 60", table.concat(waits, " "))
ok("in turn with the fastest and the wanted mode, the other display is left alone", table.concat(modes, " ") == ("desc:LG TV=highrr desc:LG TV=preferred "):rep(3) .. "desc:LG TV=highrr", table.concat(modes, " "))
black.width, black.height = 3840, 2160
local l = pauses(); sent, timers = {}, {}; l[1].f(); local last
for _, x in ipairs(sent) do if x[1] == "monitor" and x[2].output == "desc:LG TV" then last = x[2] end end
ok("it lights up: wanted place and mode once more", last and last.mode ~= "highrr" and last.position ~= "auto", last and last.mode)
l = pauses(); sent, timers = {}, {}; l[1].f()
ok("then it is quiet", #sent == 0 and #timers == 0, #sent .. " " .. #timers)
black.width, black.height, black.enabled = 0, 0, false; NXD.look(); l = pauses(); sent, timers = {}, {}; l[1].f()
ok("a display that is switched off is not black", #sent == 0 and #timers == 0, #sent)

-- a Remote Desktop screen stays a while after its client has left: a display connected then must touch the real one, without a hole for the pointer
local function connected_beside(rdp_x)
    local real, remote, new = screen("DP-1", "Dell U27"), screen("RDP-1", ""), screen("DP-4", "LG IPS"); remote.x, new.x = rdp_x, 9999
    NXD.pos = {}; change({ real, remote }); change({ real, remote, new })
    for _, x in ipairs(sent) do if x[1] == "monitor" and x[2].output == "desc:LG IPS" then return x[2].position end end
end
ok("a new display touches the real one, the remote screen is far away", connected_beside(11920) == "1920x0", connected_beside(11920))
ok("it never lands on a remote screen", connected_beside(1920) == "3840x0", connected_beside(1920))

local srgb = open("/usr/share/color/icc/colord/sRGB.icc"); if srgb then srgb:close() end
write("/screen.icc", "")
ok("a screen without a colour profile is told nothing about one", NXD.icc("one", nil) == nil and NXD.icc("one", "") == nil, "something")
ok("a profile that is gone counts as none", NXD.icc("one", dir .. "/gone.icc") == nil, "gone")
ok("a profile goes to its screen", NXD.icc("one", dir .. "/screen.icc") == dir .. "/screen.icc", "not")
ok("taken away again: plain sRGB, as the compositor would keep it", NXD.icc("one", "") == (srgb and "/usr/share/color/icc/colord/sRGB.icc" or nil) and NXD.icc("two", "") == nil, NXD.icc("one", ""))

package.loaded["custom.mission"], package.loaded["custom.snap"], package.loaded["custom.lock"], package.loaded["custom.carry"] = true, true, true, true
os.execute("mkdir -p '" .. dir .. "/bin'"); write("/bin/ollama", "")
os.getenv = function(k) if k == "PATH" then return dir .. "/bin" end return (k == "HOME" or k == "XDG_RUNTIME_DIR") and dir or getenv(k) end
ok("a program outside /usr/bin is found", installed("ollama") and not installed("libreoffice"), installed("ollama"))
package.loaded["hyprland.lib"], package.loaded["hyprland.variables"] = true, nil
fresh({ version = "0.57.2" }); dofile(from .. "/hyprland/keybinds.lua")
ok("its shortcut is there, that of a missing one is not", W.keys["SUPER + SHIFT + ALT + mouse:273"] and not W.keys["CTRL + SUPER + SHIFT + ALT + W"], "wrong")
local plain = {}; for k in pairs(W.keys) do plain[k] = true end
ok("without your own file: the number keys, the volume and the pictures of the screen work as with it", plain["SUPER + code:12"] and plain.XF86AudioRaiseVolume and plain.Print and plain["ALT + Print"], "missing")
fresh({ get_devices = { { name = "a mouse" } } }); W.keys = {}; dofile(from .. "/custom/keybinds.lua")
for k in pairs(W.keys) do ok("set in one place only: " .. k, not plain[k] or k == "SUPER + D" or k:find("+ L$"), "twice") end
W.keys.XF86TouchpadToggle()
ok("no touchpad: it doesn't say that it is off", not told("exec_cmd", "Touchpad off"), sent[1] and sent[1][2])
W.get_devices, sent = { { name = "alpsps/2-alps-glidepoint" } }, {}; NX_TOUCHPAD.on = true; W.keys.XF86TouchpadToggle()
ok("an ALPS touchpad is switched off", told("device", "glidepoint") and told("exec_cmd", "Touchpad off"), #sent)
sent = {}
ok("the shell switches it back without a message", NX_TOUCHPAD.set(true) and told("device", "glidepoint") and not told("exec_cmd", "Touchpad"), #sent)

os.execute("rm -rf '" .. dir .. "'")
print(failed == 0 and ("%d checks"):format(n) or ("%d of %d failed"):format(failed, n)); os.exit(failed == 0)
