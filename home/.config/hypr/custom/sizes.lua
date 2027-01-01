-- A window you resized opens with that size again, as on macOS and Windows.  Loaded from custom/rules.lua, right after
-- nexus-float-size: the last rule with a size wins, so your own rules (~/.config/nexusos/my) still come after these.
--
-- Hyprland's own persistent_size was tried: it also keeps the size of a maximised window, and forces the old size on an
-- app that asks for another one (a picture viewer fits its window to the picture). So the size counts only while the app
-- gets the very size it got when you changed it. An app that remembers its size itself asks for the new one.
-- Kept in ~/.local/state/nexus/window-sizes: app class, the size it gets by itself, your size. No titles.
local room = require("custom.room")
local DIR = os.getenv("HOME") .. "/.local/state/nexus"
local FILE, PER_APP, APPS = DIR .. "/window-sizes", 4, 60
-- the windows that are open and the size each got by itself: a reload of the config forgets every variable
local OPEN = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/nexus-window-sizes"
local SKIP = "^(pavucontrol|org%.pulseaudio%.pavucontrol|nm%-connection%-editor|xdg%-desktop%-portal.*|org%.freedesktop%.impl%.portal.*|hyprland%-share%-picker"
    .. "|hyprpolkitagent|polkit%-.*|org%.kde%.polkit.*|gcr%-prompter|pinentry%-.*|lxqt%-policykit%-agent|nm%-openconnect%-auth%-dialog|Zotero"
    .. "|org%.quickshell|nexus%-.*|org%.gnome%.NautilusPreviewer|steam_app_.*|gamescope)$"
local BASE = NXFLOAT       -- { title = windows with a size of their own, size = { what any other window gets } }

for _, s in ipairs(NXSIZES and NXSIZES.subs or {}) do pcall(function() s:remove() end) end
-- kept: class -> { { its w, its h, w, h }, newest first }; order: classes, oldest first; slot: class -> number of its rule
NXSIZES = { kept = {}, order = {}, slot = {}, subs = {}, seen = {} }
local S = NXSIZES

local function skip(class)
    if class == "" or class:find("%c") then return true end
    for alt in SKIP:sub(3, -3):gmatch("[^|]+") do if class:match("^" .. alt .. "$") then return true end end
    return false
end
local function near(a, b) return math.abs(a - b) < 2 end

-- A rule with the name of an earlier one takes its place in the order; so the places are taken at the start.
local function slot(i, class)
    local size, match = { BASE.size[1], BASE.size[2] }, { class = "^nexus-none$" }
    for k = class and #S.kept[class] or 0, 1, -1 do
        local e = S.kept[class][k]
        local same = ("(abs((%s)-%d)<2&&abs((%s)-%d)<2)"):format(BASE.size[1], e[1], BASE.size[2], e[2])
        size[1] = ("%s?min(%d,monitor_w*0.94):(%s)"):format(same, e[3], size[1])
        size[2] = ("%s?min(%d,monitor_h-144):(%s)"):format(same, e[4], size[2])
    end
    if class then match = { class = "^(" .. class:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?{}|\\]", "\\%0") .. ")$", title = BASE.title, modal = false } end
    hl.window_rule({ name = "nexus-size-" .. i, match = match, size = size })
end

local function write(path, each)
    local f = io.open(path .. ".new", "w")
    if not f then return end
    local ok = true
    each(function(...) ok = f:write(table.concat({ ... }, "\t"), "\n") and ok end)
    if f:close() and ok then os.rename(path .. ".new", path) else os.remove(path .. ".new") end    -- full disk: the old list stays
end
local function save()
    write(FILE, function(line) for _, c in ipairs(S.order) do for i = #S.kept[c], 1, -1 do line(c, table.unpack(S.kept[c][i])) end end end)
end
local function save_open() write(OPEN, function(line) for a, s in pairs(S.seen) do line(a, s[1], s[2], s[3]) end end) end

local function keep(class, aw, ah, w, h)     -- your size is the one it gets anyway: nothing to remember
    local list, old = S.kept[class] or {}, nil
    for i, k in ipairs(list) do if near(k[1], aw) and near(k[2], ah) then old = table.remove(list, i); break end end
    if not near(w, aw) or not near(h, ah) then table.insert(list, 1, { aw, ah, w, h }) elseif not old then return false end
    while #list > PER_APP do table.remove(list) end
    for i, c in ipairs(S.order) do if c == class then table.remove(S.order, i); break end end
    S.kept[class], S.order[#S.order + 1] = list, class
    if not S.slot[class] then
        if #S.order > APPS then
            local c = table.remove(S.order, 1)
            S.slot[class], S.slot[c], S.kept[c] = S.slot[c], nil, nil
        else S.slot[class] = #S.order end
    end
    return true
end

local function plain(w) return w and w.floating and (w.fullscreen or 0) == 0 and not (NXMAX and NXMAX.want[w.address]) end
-- at a side and at the top or bottom: snapped there (halves, quarters). Or the on-screen keyboard has made it smaller.
local function placed(w)
    local m = w.monitor
    if not m or not m.x then return false end
    local L, T, R, B = room.area(m)
    local x, y, r, b = w.at.x, w.at.y - room.bar(w), w.at.x + w.size.x, w.at.y + w.size.y
    local function at(a, e) return math.abs(a - e) < 16 end
    return (at(x, L) or at(r, R)) and (at(y, T) or at(b, B)) or (m.reserved and (m.reserved.bottom or 0) > 200)
end

function S.opened(w)
    local class = w and w.class or ""
    if not plain(w) or skip(class) then return end
    local x, y = math.floor(w.size.x), math.floor(w.size.y)
    local W, H = math.huge, math.huge
    if w.monitor and w.monitor.width then W, H = room.screen(w.monitor); W, H = W * 0.94, H - 144 end
    for _, k in ipairs(S.kept[class] or {}) do      -- it opened with your size, on a small screen cut to fit
        if near(math.min(k[3], W), x) and near(math.min(k[4], H), y) then x, y = k[1], k[2]; break end
    end
    S.seen[w.address] = { x, y, class, math.floor(w.size.x), math.floor(w.size.y) }
    save_open()
end

function S.closed(w)
    local a = w and S.seen[w.address]
    if not a then return end
    S.seen[w.address] = nil
    save_open()
    local x, y = math.floor(w.size.x), math.floor(w.size.y)
    if not plain(w) or x < 100 or y < 60 or placed(w) then return end
    if a[4] and near(a[4], x) and near(a[5], y) then return end     -- as it opened: what is kept stays
    if keep(a[3], a[1], a[2], x, y) then save(); slot(S.slot[a[3]], a[3]) end
end

do
    local f = io.open(FILE, "r")
    if not f then os.execute("mkdir -p '" .. DIR:gsub("'", "'\\''") .. "'") end
    for line in f and f:lines() or function() end do
        local c, aw, ah, w, h = line:match("^([^\t]+)\t(%d%d?%d?%d?%d?)\t(%d%d?%d?%d?%d?)\t(%d%d%d%d?%d?)\t(%d%d%d?%d?%d?)$")
        if c and not skip(c) and tonumber(h) >= 60 then keep(c, tonumber(aw), tonumber(ah), tonumber(w), tonumber(h)) end
    end
    if f then f:close() end
    local of = {}
    for c, i in pairs(S.slot) do of[i] = c end
    for i = 1, APPS do slot(i, of[i]) end
    f = io.open(OPEN, "r")
    for line in f and f:lines() or function() end do
        local a, x, y, c = line:match("^(%S+)\t(%d+)\t(%d+)\t([^\t]+)$")
        local w = a and hl.get_window("address:" .. a)
        if w and w.class == c then S.seen[a] = { tonumber(x), tonumber(y), c } end     -- the address of a closed window is used again
    end
    if f then f:close() end
end
S.subs[1] = hl.on("window.open", function(w) pcall(S.opened, w) end)
S.subs[2] = hl.on("window.close", function(w) pcall(S.closed, w) end)
