-- A damaged file of the Hyprland config must not take the others with it. Run: lua config.test.lua [folder of hyprland.lua]
local from = arg[1] or (os.getenv("HOME") .. "/.config/hypr")
local dir = os.tmpname(); os.remove(dir)
local names = { "hyprland/lib/init", "hyprland/services/init", "hyprland/env", "hyprland/execs", "hyprland/general", "hyprland/rules", "hyprland/colors", "hyprland/keybinds",
    "hyprland/shellOverrides/main", "custom/env", "custom/execs", "custom/general", "custom/rules", "custom/keybinds", "monitors" }
os.execute(("mkdir -p '%s/.config/hypr/hyprland/'{lib,services,shellOverrides} '%s/.config/hypr/custom' '%s/.config/nexusos/my'"):gsub("%%s", dir):gsub("^(.*)$", "bash -c \"%1\""))
local function write(path, text) local f = assert(io.open(dir .. path, "w")); f:write(text); f:close() end
local getenv, failed, n = os.getenv, 0, 0
os.getenv = function(k) if k == "HOME" then return dir end return getenv(k) end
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
os.execute("rm -rf '" .. dir .. "'")
print(failed == 0 and ("%d checks"):format(n) or ("%d of %d failed"):format(failed, n)); os.exit(failed == 0)
