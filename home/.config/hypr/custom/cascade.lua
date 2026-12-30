-- cascade new floating windows, like macOS / Windows 11.
-- Every app opens floating and centred at the same default size (custom/rules.lua), so without this each new
-- window covered the previous one exactly. A new window that lands on the top-left corner of another window on
-- the same desktop moves +32/+32 until its spot is free; past the work area's right edge it starts again at the
-- left, past the bottom edge at the top (below the bar). The first window on a desktop stays centred.
-- Skipped: windows with their own placement (PiP, auth prompts, pickers, portals, Settings, NexusOS helpers),
-- fullscreen windows and special workspaces (minimized).
-- Reference: macOS/Win11 cascade (about 22-30 px); Hyprland Lua events as used in custom/fullscreen.lua.
local STEP, TOL, MARGIN = 32, 10, 24
local room = require("custom.room")
local SKIP_CLASS = "^(pavucontrol|org%.pulseaudio%.pavucontrol|nm%-connection%-editor|xdg%-desktop%-portal.*|hyprland%-share%-picker"
    .. "|hyprpolkitagent|polkit%-.*|gcr%-prompter|pinentry%-.*|lxqt%-policykit%-agent|org%.quickshell|nexus%-.*|steam)$"

local function skip(w)
    local c, t = w.class or "", w.title or ""
    for alt in SKIP_CLASS:sub(3, -3):gmatch("[^|]+") do
        if c:match("^" .. alt .. "$") then return true end
    end
    return t:match("^[Pp]icture[%- ]?[Ii]n[%- ]?[Pp]icture") ~= nil
end

local function place(addr)
    local w = hl.get_window("address:" .. addr)
    if not w or not w.mapped or not w.floating or (w.fullscreen or 0) ~= 0 then return end
    local ws = w.workspace
    if not ws or not ws.id or ws.id < 1 or skip(w) then return end
    pcall(room.keep, w)
    w = hl.get_window("address:" .. addr) or w
    local others = {}
    for _, o in ipairs(hl.get_workspace_windows(ws.id) or {}) do
        if o.address ~= w.address and o.mapped and o.floating and (o.fullscreen or 0) == 0 then others[#others + 1] = o end
    end
    if #others == 0 then return end
    local function taken(x, y)
        for _, o in ipairs(others) do
            if math.abs(o.at.x - x) < TOL and math.abs(o.at.y - y) < TOL then return true end
        end
        return false
    end
    local x, y = w.at.x, w.at.y
    if not taken(x, y) then return end
    local m = w.monitor or hl.get_active_monitor()
    if not m then return end
    local L, T, R, B = room.area(m)
    local top = T + room.bar(w)       -- its title bar, too, below the bar
    T = math.max(top, math.min(top + MARGIN, B - w.size.y))
    L, R, B = L + MARGIN, R - MARGIN, B - MARGIN
    for _ = 1, 64 do
        x, y = x + STEP, y + STEP
        if x + w.size.x > R then x = L end
        if y + w.size.y > B then y = T end          -- each for itself: a window as high as the screen still goes sideways
        if not taken(x, y) then break end
    end
    hl.dispatch(hl.dsp.window.move({ x = math.floor(x), y = math.floor(y), window = "address:" .. addr }))
end

hl.on("window.open", function(w)
    if not w then return end
    local addr = w.address
    -- after the open rules (float / size / center) have been applied
    hl.timer(function() pcall(place, addr) end, { timeout = 60, type = "oneshot" })
end)
