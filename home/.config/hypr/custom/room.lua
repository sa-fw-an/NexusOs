-- The room a window has: the screen without what the bar and the on-screen keyboard keep for themselves, and our title bar,
-- which stands ABOVE the window's own box. Hyprland leaves the title bar out when it centres a new window, so a tall one had
-- it partly under the top bar, where it cannot be taken hold of.
local M = {}

function M.area(m)              -- left, top, right, bottom, in the numbers windows are placed with
    local s, r = m.scale or 1, m.reserved or {}
    local w, h = m.width or 1920, m.height or 1080
    if (m.transform or 0) % 2 == 1 then w, h = h, w end         -- a rotated screen
    return m.x + (r.left or 0), m.y + (r.top or 0), m.x + w / s - (r.right or 0), m.y + h / s - (r.bottom or 0)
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

-- The bar came, or takes more room than before (at login windows open first; another setup has its bar elsewhere): windows
-- that were clear of it step aside, and get smaller only if they no longer fit. One that somebody put half off the screen stays.
local before = {}               -- monitor name -> its free area when last seen

local function aside(w, o, n)   -- o, n: the free area before and now { left, top, right, bottom }
    local b = M.bar(w)
    local x, y, r, d = w.at.x, w.at.y, w.at.x + w.size.x, w.at.y + w.size.y
    local W, H = w.size.x, w.size.y
    if y - b >= o[2] and y - b < n[2] then y = n[2] + b end
    if x >= o[1] and x < n[1] then x = n[1] end
    if d <= o[4] and y + H > n[4] then y = math.max(n[2] + b, n[4] - H); H = math.min(H, n[4] - y) end
    if r <= o[3] and x + W > n[3] then x = math.max(n[1], n[3] - W); W = math.min(W, n[3] - x) end
    if W < 200 or H < 120 then return end
    local sel = "address:" .. w.address
    if W ~= w.size.x or H ~= w.size.y then hl.dispatch(hl.dsp.window.resize({ x = math.floor(W), y = math.floor(H), window = sel })) end
    if x ~= w.at.x or y ~= w.at.y then hl.dispatch(hl.dsp.window.move({ x = math.ceil(x), y = math.ceil(y), window = sel })) end
end

function M.look()
    for _, m in ipairs(hl.get_monitors()) do
        local o, n = before[m.name], { M.area(m) }
        before[m.name] = n
        if o and (n[1] > o[1] or n[2] > o[2] or n[3] < o[3] or n[4] < o[4]) then
            for _, w in ipairs(hl.get_windows()) do
                if w.floating and (w.fullscreen or 0) == 0 and w.monitor and w.monitor.name == m.name
                    and not (w.workspace and (w.workspace.name or ""):find("^special")) then pcall(aside, w, o, n) end
            end
        end
    end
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

return M
