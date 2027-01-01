-- A window you resized opens with that size again, as on macOS and Windows.  Loaded from custom/general.lua.
--
-- Hyprland's own persistent_size was tried: it also keeps the size of a maximised window, and forces the old size on an
-- app that asks for another one (a picture viewer fits its window to the picture). So the size counts only while the app
-- asks for the very size it asked for when you changed it. An app that remembers its size itself asks for the new one.
-- Kept in ~/.local/state/nexus/window-sizes: app class, the size it asks for, your size. No titles.
local DIR = os.getenv("HOME") .. "/.local/state/nexus"
local FILE, PER_APP, APPS = DIR .. "/window-sizes", 4, 200
local SKIP = "^(pavucontrol|org%.pulseaudio%.pavucontrol|nm%-connection%-editor|xdg%-desktop%-portal.*|org%.freedesktop%.impl%.portal.*|hyprland%-share%-picker"
    .. "|hyprpolkitagent|polkit%-.*|org%.kde%.polkit.*|gcr%-prompter|pinentry%-.*|lxqt%-policykit%-agent|nm%-openconnect%-auth%-dialog|Zotero"
    .. "|org%.quickshell|nexus%-.*|org%.gnome%.NautilusPreviewer|steam_app_.*|gamescope)$"

if NXSIZES then
    for _, s in ipairs(NXSIZES.subs or {}) do pcall(function() s:remove() end) end
    for _, r in pairs(NXSIZES.rules or {}) do pcall(function() r:set_enabled(false) end) end
end
-- kept: class -> { { asked w, asked h, w, h }, newest first }; order: classes, oldest first; seen: address -> size it asked for
NXSIZES = { kept = {}, order = {}, rules = {}, subs = {}, seen = NXSIZES and NXSIZES.seen or {} }
local S = NXSIZES

local function skip(class)
    if class == "" or class:find("%c") then return true end
    for alt in SKIP:sub(3, -3):gmatch("[^|]+") do if class:match("^" .. alt .. "$") then return true end end
    return false
end

-- window_w is what the app asks for; what it gets without us is cut to the screen (nexus-float-size in custom/rules.lua)
local CUT = { "min(window_w,monitor_w*0.94)", "min(window_h,monitor_h-144)" }
local function rule(class)
    if S.rules[class] then S.rules[class]:set_enabled(false) end
    local size = { CUT[1], CUT[2] }
    for i = #S.kept[class], 1, -1 do
        local k = S.kept[class][i]
        local same = ("(abs(%s-%d)<2&&abs(%s-%d)<2)"):format(CUT[1], k[1], CUT[2], k[2])
        size[1] = ("%s?min(%d,monitor_w*0.94):(%s)"):format(same, k[3], size[1])
        size[2] = ("%s?min(%d,monitor_h-144):(%s)"):format(same, k[4], size[2])
    end
    S.rules[class] = hl.window_rule({ match = { class = "^(" .. class:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?{}|\\]", "\\%0") .. ")$", modal = false }, size = size })
end

local function save()
    local f = io.open(FILE .. ".new", "w")
    if not f then os.execute("mkdir -p '" .. DIR:gsub("'", "'\\''") .. "'"); f = io.open(FILE .. ".new", "w") end
    if not f then return end
    local ok = true
    for _, c in ipairs(S.order) do for i = #S.kept[c], 1, -1 do ok = f:write(c, "\t", table.concat(S.kept[c][i], "\t"), "\n") and ok end end
    if f:close() and ok then os.rename(FILE .. ".new", FILE) else os.remove(FILE .. ".new") end    -- full disk: the old list stays
end

local function keep(class, aw, ah, w, h)     -- your size is the one it asks for: nothing to remember
    local list, old = S.kept[class] or {}, nil
    for i, k in ipairs(list) do if math.abs(k[1] - aw) < 2 and math.abs(k[2] - ah) < 2 then old = table.remove(list, i); break end end
    if math.abs(w - aw) >= 2 or math.abs(h - ah) >= 2 then table.insert(list, 1, { aw, ah, w, h }) elseif not old then return false end
    while #list > PER_APP do table.remove(list) end
    for i, c in ipairs(S.order) do if c == class then table.remove(S.order, i); break end end
    S.kept[class], S.order[#S.order + 1] = list, class
    if #S.order > APPS then
        local c = table.remove(S.order, 1)
        if S.rules[c] then S.rules[c]:set_enabled(false) end
        S.kept[c], S.rules[c] = nil, nil
    end
    return true
end

local function plain(w) return w and w.floating and (w.fullscreen or 0) == 0 and not (NXMAX and NXMAX.want[w.address]) end

function S.opened(w)
    if not plain(w) or skip(w.class or "") then return end
    local x, y = math.floor(w.size.x), math.floor(w.size.y)
    for _, k in ipairs(S.kept[w.class] or {}) do if math.abs(k[3] - x) < 2 and math.abs(k[4] - y) < 2 then x, y = k[1], k[2]; break end end
    S.seen[w.address] = { x, y }
end

function S.closed(w)
    local a = w and S.seen[w.address]
    if not a then return end
    S.seen[w.address] = nil
    local x, y = math.floor(w.size.x), math.floor(w.size.y)
    if not plain(w) or x < 100 or y < 60 then return end
    if keep(w.class, a[1], a[2], x, y) then rule(w.class); save() end
end

do
    local f = io.open(FILE, "r")
    for line in f and f:lines() or function() end do
        local c, aw, ah, w, h = line:match("^([^\t]+)\t(%d+)\t(%d+)\t(%d+)\t(%d+)$")
        if c and not skip(c) and tonumber(w) >= 100 and tonumber(h) >= 60 then keep(c, tonumber(aw), tonumber(ah), tonumber(w), tonumber(h)) end
    end
    if f then f:close() end
    for c in pairs(S.kept) do pcall(rule, c) end
end
S.subs[1] = hl.on("window.open", function(w) pcall(S.opened, w) end)
S.subs[2] = hl.on("window.close", function(w) pcall(S.closed, w) end)
