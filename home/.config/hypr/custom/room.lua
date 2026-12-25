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

return M
