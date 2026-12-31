-- Floating and tiling windows (~/.config/hypr/custom/tiling.lua). Run: lua tiling.test.lua [path of tiling.lua]
local file = arg[1] or (os.getenv("HOME") .. "/.config/hypr/custom/tiling.lua")
local dir = os.tmpname(); os.remove(dir); os.execute("mkdir -p " .. dir)
local getenv = os.getenv
os.getenv = function(k) if k == "XDG_STATE_HOME" then return dir end return getenv(k) end
local bars = {} -- the title bar plugin; nil: not loaded
local wins, handlers, timers, sent, active, failed, n
local function win(t)
    t.mapped, t.fullscreen, t.tags = true, t.fullscreen or 0, t.tags or {}
    t.at, t.size = t.at or { x = 100, y = 100 }, t.size or { x = 800, y = 500 }
    t.monitor = { name = "a", x = 0, y = 0, width = 1920, height = 1080, scale = 1 }
    if t.floating == nil then t.floating = true end
    wins[#wins + 1] = t; return t
end
local function find(s) for _, w in ipairs(wins) do if "address:" .. w.address == s then return w end end end
local function has(w, t) for _, x in ipairs(w.tags) do if x == t then return true end end return false end
local function d(name) return function(a) return { name = name, a = a } end end
local function start(saved)
    wins, handlers, timers, sent, active = {}, {}, {}, {}, nil
    NXTILE, NXMAX = nil, { want = {} }
    if saved then local f = io.open(dir .. "/nexus/window-layout", "w"); f:write(saved, "\n"); f:close() else os.remove(dir .. "/nexus/window-layout") end
    local rule = { on = true, set_enabled = function(self, v) self.on = v end }
    NXTILE = { waiting = {}, float_rule = rule }
    hl = { get_window = find, get_windows = function() return wins end, get_active_window = function() return active end,
        plugin = { hyprbars = bars }, window_rule = function(r) assert(bars or not r["hyprbars:no_bar"], "unknown field"); return { set_enabled = function() end } end, config = function(c) if c.general then layout = c.general.layout end end, on = function(e, f) handlers[e] = f end, timer = function(f) timers[#timers + 1] = f end,
        dsp = { layout = d("layout"), focus = d("focus"), exec_cmd = d("exec"), window = { float = d("float"), center = d("center"), alter_zorder = d("z"), tag = d("tag"), resize = d("resize"), move = d("move"), fullscreen = d("fs") } },
        dispatch = function(x)
            sent[#sent + 1] = x
            local w = type(x.a) == "table" and x.a.window and find(x.a.window)
            if x.name == "tag" and w then
                local t = x.a.tag:sub(2)
                for i = #w.tags, 1, -1 do if w.tags[i] == t then table.remove(w.tags, i) end end
                if x.a.tag:sub(1, 1) == "+" then w.tags[#w.tags + 1] = t end
            elseif x.name == "float" and w then w.floating = x.a.action == "enable"
            elseif x.name == "fs" and w then w.fullscreen = 0
            elseif x.name == "resize" and w then w.size = { x = x.a.x, y = x.a.y } end
        end }
    NXWM = { float_tile = function(w) w = w or active; w.floating = not w.floating end }
    dofile(file)
    return rule
end
failed, n = 0, 0
local function ok(what, v) n = n + 1; if not v then failed = failed + 1; print("FAIL " .. what) end end

bars = nil; ok("loads without the title bar plugin", pcall(start) and handlers["window.open"] ~= nil); bars = {}
local rule = start()
ok("floats at first", NXTILE.on == false and rule.on)
local a, b = win({ address = "1", class = "kitty" }), win({ address = "2", class = "org.gnome.Nautilus", tags = { "nx-nobar" } })
local set, pip = win({ address = "3", class = "org.quickshell", title = "Settings" }), win({ address = "4", class = "brave", title = "Picture-in-picture" })
local dlg, pin = win({ address = "5", class = "kitty", tags = { "nx-modal*" } }), win({ address = "6", class = "mpv", pinned = true })
local max, full = win({ address = "7", class = "code", fullscreen = 1 }), win({ address = "8", class = "game", fullscreen = 2 })
NXMAX.want["7"] = true
active = a; NXTILE.toggle()
ok("windows tile", not a.floating and not b.floating and not rule.on)
ok("no title bar on a tile", has(a, "nx-nobar"))
ok("dialogs and helpers float", set.floating and pip.floating and dlg.floating and pin.floating)
ok("a maximised window joins the tiles", max.fullscreen == 0 and not max.floating and not NXMAX.want["7"])
ok("a full-screen window is left alone", full.fullscreen == 2 and full.floating)
full.fullscreen = 0; handlers["window.fullscreen"](full); for _, f in ipairs(timers) do f() end
ok("and tiles when it leaves full screen", not full.floating)
sent = {}
ok("arrows move the focus", NXTILE.key("left") and sent[1].name == "focus" and sent[1].a.direction == "l")
ok("SUPER+Z turns the split", NXTILE.key("pick") and sent[2].name == "layout")
ok("the window menu stays", NXTILE.key("menu") == false)
active = set; ok("a floating window still snaps", NXTILE.key("left") == false)
local c = win({ address = "9", class = "kitty", floating = false, size = { x = 1900, y = 1000 } }); handlers["window.open"](c)
ok("a new window has no title bar", has(c, "nx-nobar"))
local pick = win({ address = "10", class = "kitty", title = "Save As", floating = false }); handlers["window.open"](pick)
ok("a dialog that opens while windows tile floats", pick.floating and not has(pick, "nx-tile"))
NXTILE.toggle()
ok("windows float again", a.floating and b.floating and c.floating and rule.on)
ok("title bars are back, own headers stay", not has(a, "nx-nobar") and has(b, "nx-nobar"))
ok("a window born as a tile gets a comfortable size", c.size.x < 1300)
ok("a window with a size of its own keeps it", a.size.x == 800 and b.size.x == 800)
ok("the choice is kept", io.open(dir .. "/nexus/window-layout"):read("l") == "floating auto")
NXTILE.toggle(); active = a; NXTILE.one()
ok("one window out of the tiles has its title bar", a.floating and not has(a, "nx-nobar") and not has(a, "nx-tile"))
NXTILE.one(); ok("and back in it has none", not a.floating and has(a, "nx-nobar"))
NXTILE.one(); NXTILE.toggle(); ok("it stays floating at the switch", a.floating and not has(a, "nx-nobar"))
NXTILE.one(); ok("tiled by hand among floating windows it keeps its bar", not a.floating and not has(a, "nx-nobar"))
NXTILE.toggle(); NXTILE.toggle(); ok("no mark is left behind", not has(a, "nx-tile") and not has(a, "nx-bare") and has(b, "nx-nobar"))
NXTILE.toggle(); local up = win({ address = "11", class = "kitty", floating = false }); up.monitor.transform = 1; handlers["window.open"](up); NXTILE.toggle()
ok("on an upright screen it is higher than wide", up.size.x < 1080 and up.size.y > up.size.x)
rule = start("tiling"); ok("tiles after a restart", NXTILE.on and not rule.on)
ok("with the layout of its style", layout == "dwindle")
rule = start("tiling scroll"); ok("the style is kept", layout == "scrolling" and NXTILE.style == "scroll")
a = win({ address = "1", class = "kitty", floating = false }); active = a
sent = {}; NXTILE.key("pick"); ok("SUPER+Z changes the column width", sent[1].a == "colresize +conf")
NXTILE.next(); ok("next style", layout == "monocle"); sent = {}; NXTILE.key("right"); ok("one at a time steps on", sent[1].a == "cyclenext")
NXTILE.next(); ok("and round again", layout == "dwindle" and NXTILE.style == "auto")
local said = {}
for _, s in ipairs({ "auto", "main", "scroll", "one" }) do
    NXTILE.pick(s); sent = {}; if NXTILE.share then NXTILE.share("-") end
    for _, x in ipairs(sent) do if x.name == "layout" then said[#said + 1] = x.a end end
end
ok("SUPER+; in every style", table.concat(said, "|") == "splitratio -0.1|mfact -0.05|colresize -0.05"); NXTILE.pick("auto")
NXTILE.pick("nonsense"); ok("an unknown style changes nothing", NXTILE.style == "auto")
NXTILE.toggle(); NXTILE.pick("main"); ok("picking a style turns tiling on", NXTILE.on and layout == "master")
rule = start("rubbish"); ok("a damaged file means floating", not NXTILE.on and rule.on)
os.execute("rm -r " .. dir)
print(string.format("%d checks, %d failed", n, failed)); os.exit(failed == 0 and 0 or 1)
