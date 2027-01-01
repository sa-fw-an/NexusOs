-- The room a window has: the screen without what the bar and the on-screen keyboard keep for themselves, and our title bar,
-- which stands ABOVE the window's own box. Hyprland leaves the title bar out when it centres a new window, so a tall one had
-- it partly under the top bar, where it cannot be taken hold of.
local M = {}

function M.screen(m)            -- width and height in the numbers windows are placed with
    local s, w, h = (m.scale or 1) > 0 and m.scale or 1, m.width or 1920, m.height or 1080
    if (m.transform or 0) % 2 == 1 then w, h = h, w end         -- a rotated screen
    return w / s, h / s
end

function M.area(m)              -- left, top, right, bottom, in the numbers windows are placed with
    local r, w, h = m.reserved or {}, M.screen(m)
    return m.x + (r.left or 0), m.y + (r.top or 0), m.x + w - (r.right or 0), m.y + h - (r.bottom or 0)
end

function M.bar(w)               -- height of our title bar on this window
    if not (hl.plugin and hl.plugin.hyprbars) then return 0 end
    for _, t in ipairs(type(w.tags) == "table" and w.tags or {}) do
        t = t:gsub("%*$", "")
        if t == "nx-nobar" or t == "nx-csd" then return 0 end
    end
    return tonumber(hl.get_config("plugin.hyprbars.bar_height")) or 0
end

-- A new window whose title bar is not in the free area, or that is higher than it: made to fit, then moved just as far as
-- needed. One that refuses to get smaller keeps its size: its title bar is on the screen, the lower end hangs out.
function M.keep(w)
    local m = w.monitor
    if not m then return end
    local _, T, _, B = M.area(m)
    local top, sel = T + M.bar(w), "address:" .. w.address
    local y, h = w.at.y, w.size.y
    if y >= top and y + h <= B then return end
    if h > B - top then
        hl.dispatch(hl.dsp.window.resize({ x = math.floor(w.size.x), y = math.floor(B - top), window = sel }))
        w = hl.get_window(sel) or w
        h = w.size.y
    end
    y = math.max(top, math.min(y, B - h))
    if y ~= w.at.y then hl.dispatch(hl.dsp.window.move({ x = math.floor(w.at.x), y = math.ceil(y), window = sel })) end
end

-- The room got smaller: the bar came or takes more (at login windows open first; another setup has its bar elsewhere), the
-- screen has another scale, resolution or rotation, or the window came to a smaller screen. Windows that were clear of the
-- edges step aside, and get smaller only if they no longer fit. One that somebody put half off the screen stays.
local before = {}               -- monitor name -> its free area when last seen
local on = {}                   -- desktop -> name of the monitor it is on
local late = {}                 -- windows that were maximised, full screen or in the Dock then -> the free area they know

local function free(m)          -- { left, top, right, bottom } from the corner of the screen: windows move along with it
    local l, t, r, b = M.area(m)
    return { l - m.x, t - m.y, r - m.x, b - m.y }
end
local function smaller(o, n) return n[1] > o[1] or n[2] > o[2] or n[3] < o[3] or n[4] < o[4] end

-- place and size of a window with a title bar of height b when the free area goes from o to n; all from the corner of the screen
function M.fitted(b, x, y, W, H, o, n)
    local r, d = x + W, y + H
    if y - b >= o[2] and y - b < n[2] then y = n[2] + b end
    if x >= o[1] and x < n[1] then x = n[1] end
    if d <= o[4] and y + H > n[4] then y = math.max(n[2] + b, n[4] - H); H = math.min(H, n[4] - y) end
    if r <= o[3] and x + W > n[3] then x = math.max(n[1], n[3] - W); W = math.min(W, n[3] - x) end
    return x, y, W, H
end

local function aside(w, o)
    local m = w.monitor
    local x, y, W, H = M.fitted(M.bar(w), w.at.x - m.x, w.at.y - m.y, w.size.x, w.size.y, o, free(m))
    if W < 200 or H < 120 then return end
    x, y = x + m.x, y + m.y
    local sel = "address:" .. w.address
    if W ~= w.size.x or H ~= w.size.y then hl.dispatch(hl.dsp.window.resize({ x = math.floor(W), y = math.floor(H), window = sel })) end
    if x ~= w.at.x or y ~= w.at.y then hl.dispatch(hl.dsp.window.move({ x = math.ceil(x), y = math.ceil(y), window = sel })) end
end

-- o: the free area this window was placed in
function M.settle(w, o)
    if not (w and w.mapped and w.floating and w.monitor and o) then return end
    if (w.fullscreen or 0) ~= 0 or (w.workspace and (w.workspace.name or ""):find("^special")) then
        late[w.address] = late[w.address] or o
        return
    end
    o, late[w.address] = late[w.address] or o, nil
    if smaller(o, free(w.monitor)) then pcall(aside, w, o) end
end
function M.known(m) return m and before[m.name] end

function M.look()
    for _, m in ipairs(hl.get_monitors()) do
        local o, n = before[m.name], free(m)
        before[m.name] = n
        if o and smaller(o, n) then
            for _, w in ipairs(hl.get_windows()) do
                if w.monitor and w.monitor.name == m.name then M.settle(w, o) end
            end
        end
    end
    for _, ws in ipairs(hl.get_workspaces() or {}) do if ws.id and ws.monitor then on[ws.id] = ws.monitor.name end end
end

-- a desktop came to another screen: moved there, or its own was unplugged
function M.moved(ws)
    if not ws or not ws.id or not ws.monitor then return end
    local o = before[on[ws.id]]
    on[ws.id] = ws.monitor.name
    if not o then return end
    for _, w in ipairs(hl.get_workspace_windows(ws.id) or {}) do M.settle(w, o) end
end

function M.back(a)              -- no longer maximised or in the Dock
    local w = late[a] and hl.get_window("address:" .. a)
    if w then M.settle(w, late[a]) end
end

local waiting = false
local function soon()
    if waiting then return end
    waiting = true
    hl.timer(function() waiting = false; pcall(M.look) end, { timeout = 250, type = "oneshot" })
end
pcall(M.look)                   -- where things are now; nothing moves
hl.on("layer.opened", soon)
hl.on("layer.closed", soon)
hl.on("monitor.layout_changed", soon)
hl.on("workspace.created", function(ws) if ws and ws.id and ws.monitor then on[ws.id] = ws.monitor.name end end)
hl.on("workspace.move_to_monitor", function(ws)
    local id = ws and ws.id
    if id then hl.timer(function() pcall(M.moved, hl.get_workspace(id)) end, { timeout = 30, type = "oneshot" }) end
end)
local function back(w)
    local a = w and w.address
    if a and late[a] then hl.timer(function() pcall(M.back, a) end, { timeout = 60, type = "oneshot" }) end
end
hl.on("window.fullscreen", back)
hl.on("window.move_to_workspace", back)
hl.on("window.close", function(w) if w then late[w.address] = nil end end)

return M
