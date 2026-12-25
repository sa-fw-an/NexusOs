-- names for desktops ("Desktop 3" -> "Mail"), set in Mission Control (double click on a desktop's label, or F2).
-- The name is the Hyprland workspace's own name, so the bar, Mission and Alt+Tab all read the same one.
-- Kept in ~/.config/nexusos/desktop-names ("<number><tab><name>" per line): Hyprland forgets a name with the empty desktop.
NXNAMES = NXNAMES or { list = nil }
local FILE = os.getenv("HOME") .. "/.config/nexusos/desktop-names"

local function load_names()
    local t = {}
    local f = io.open(FILE, "r")
    if f then
        for line in f:lines() do
            local id, name = line:match("^(%d+)\t(.+)$")
            if id then t[tonumber(id)] = name end
        end
        f:close()
    end
    return t
end

local function save_names()
    local ids = {}
    for id in pairs(NXNAMES.list) do ids[#ids + 1] = id end
    table.sort(ids)
    local f = io.open(FILE .. ".tmp", "w")
    if not f then return end
    local ok = true
    for _, id in ipairs(ids) do ok = f:write(id, "\t", NXNAMES.list[id], "\n") and ok end
    -- on a full disk the old names stay (the error may come as late as close)
    if f:close() and ok then os.rename(FILE .. ".tmp", FILE) else os.remove(FILE .. ".tmp") end
end

-- give an existing desktop its name (back to its number without one)
function NXNAMES.apply(id)
    local ws = hl.get_workspace(id)
    if not ws or ws.special then return end
    local want = NXNAMES.list[id] or tostring(id)
    if ws.name ~= want then hl.dispatch(hl.dsp.workspace.rename({ workspace = id, name = want })) end
end

function NXNAMES.set(id, name)
    name = (name or ""):gsub("%c", " "):gsub("^%s+", ""):gsub("%s+$", "")
    if name == "" or name == tostring(id) or name == "Desktop " .. id then name = nil end
    NXNAMES.list[id] = name
    save_names()
    NXNAMES.apply(id)
end

-- desktops were renumbered in Mission: { [old number] = new number }; a number that is not listed was closed
-- (all: every desktop of that screen, old numbers included)
function NXNAMES.move(map, all)
    local old, any = {}, false
    for _, id in ipairs(all) do
        old[id] = NXNAMES.list[id]
        any = any or old[id] ~= nil
        NXNAMES.list[id] = nil
    end
    if not any then return end
    for from, to in pairs(map) do NXNAMES.list[to] = old[from] end
    save_names()
    for _, id in ipairs(all) do NXNAMES.apply(id) end
end

NXNAMES.list = load_names()
for id in pairs(NXNAMES.list) do NXNAMES.apply(id) end
if not NXNAMES.hooked then
    NXNAMES.hooked = true
    hl.on("workspace.created", function(ws)
        local id = ws and ws.id
        if id and NXNAMES.list[id] then NXNAMES.apply(id) end
    end)
end
