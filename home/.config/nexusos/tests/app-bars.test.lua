-- lua app-bars.test.lua [custom folder] : which windows get our title bar (hypr/custom/termbar.lua, section 5), without a compositor
local DIR = arg[1] or os.getenv("HOME") .. "/.config/hypr/custom"
local bad, n = 0, 0
local function eq(what, got, want) n = n + 1; if got ~= want then bad = bad + 1; print("FAIL " .. what .. ": " .. tostring(got) .. ", not " .. tostring(want)) end end
local home = os.tmpname(); os.remove(home); os.execute("mkdir -p '" .. home .. "/.config/hypr/custom'")
local getenv, open, maps = os.getenv, io.open, ""
os.getenv = function(k) if k == "HOME" then return home end return getenv(k) end
io.open = function(p, m) if p:find("^/proc/") then return { read = function() return maps end, close = function() end } end return open(p, m) end
local function bare(text) if not text then os.remove(home .. "/.config/hypr/custom/bare.lua") return end local f = open(home .. "/.config/hypr/custom/bare.lua", "w"); f:write(text); f:close() end

local own, tags, ran
local function any() return setmetatable({}, { __index = function() return any() end, __call = function() return any() end }) end
local function load(keep)
    if not keep then NXBAR = nil end
    tags, ran = 0, {}
    hl = setmetatable({ config = function() end, on = function() end, exec_cmd = function(c) ran[#ran + 1] = c end, dispatch = function() tags = tags + 1 end,
        plugin = { load = function() end, hyprbars = { client_decorated = function() return own end, add_button = function() end } } }, { __index = function() return any() end })
    dofile(DIR .. "/termbar.lua")
end
local function window(class, t) tags = 0; NXBAR.on_open({ class = class, pid = 1, address = "0x1", tags = t }); return tags end
maps = "/usr/lib/libgtk-4.so"

local f = assert(open(DIR .. "/bare.lua")); local shipped = f:read("a"); f:close()
bare(shipped); load(); own = true; eq("the shipped list: kitty gets ours", window("kitty"), 0)
bare('return { ["kitty"] = true, ["com.nousresearch.hermes"] = true }'); load(); own = true -- as written where Hermes has its add-on
eq("kitty gets ours", window("kitty"), 0); eq("Hermes gets ours", window("com.nousresearch.hermes"), 0); eq("nothing is started for them", #ran, 0)
eq("an app with its own bar keeps it", window("some.app"), 1); eq("and is told", ran[1], "$HOME/.local/bin/nexus-app-bars --seen 'some.app'")
window("some.app"); eq("once", #ran, 1)
window("it's; x"); eq("quoted", ran[2], [[$HOME/.local/bin/nexus-app-bars --seen 'it'\''s; x']])
own = false; eq("a window without its own bar", window("other"), 0); eq("is not told", #ran, 2)
own = true; maps = "/usr/lib/libadwaita-1.so"; eq("libadwaita keeps its header", window("org.x"), 1); eq("and is not told", #ran, 2)
maps = "x"; window("popup", { "nx-nobar*" }); eq("a window with a rule is not told", #ran, 2)
bare('return { kitty = true, ["some.app"] = true }'); NXBAR.load_bare(); eq("a new entry counts at once", window("some.app"), 0); eq("one that went, too", window("com.nousresearch.hermes"), 1)
bare("return {"); NXBAR.load_bare(); eq("a broken list: the last one stays", window("some.app"), 0)
bare("return 7"); load(); eq("no good list at login: kitty", window("kitty"), 0); eq("no good list: the others keep theirs", window("some.app"), 1)
bare(nil); load(); eq("no list at login: kitty", window("kitty"), 0)
load(true); eq("the file read again", window("kitty"), 0)
os.execute("rm -rf '" .. home .. "'")
print(bad == 0 and ("%d checks"):format(n) or ("%d of %d failed"):format(bad, n)); os.exit(bad == 0)
