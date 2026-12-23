-- cascade new floating windows, like macOS / Windows 11.
-- Every app opens floating and centred at the same default size (custom/rules.lua), so without this each new
-- window covered the previous one exactly. A new window that lands on the top-left corner of another window on
-- the same desktop moves +32/+32 until its spot is free; past the work area's right/bottom edge it wraps to the
-- top-left of the work area (below the bar). The first window on a desktop stays centred.
-- Skipped: windows with their own placement (PiP, auth prompts, pickers, portals, Settings, NexusOS helpers),
-- fullscreen windows and special workspaces (minimized).
-- Reference: macOS/Win11 cascade (about 22-30 px); Hyprland Lua events as used in custom/fullscreen.lua.
local STEP, TOL, MARGIN = 32, 10, 24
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
    local s = (m and m.scale) or 1
    local mw, mh = m and m.width or 1920, m and m.height or 1080
    if m and (m.transform or 0) % 2 == 1 then mw, mh = mh, mw end      -- a rotated screen
    local r = (m and m.reserved) or {}
    local mx, my = m and m.x or 0, m and m.y or 0
    local L, T = mx + (r.left or 0) + MARGIN, my + (r.top or 0) + MARGIN
    local R = mx + mw / s - (r.right or 0) - MARGIN
    local B = my + mh / s - (r.bottom or 0) - MARGIN
    for _ = 1, 64 do
        x, y = x + STEP, y + STEP
        if x + w.size.x > R or y + w.size.y > B then x, y = L, T end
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
