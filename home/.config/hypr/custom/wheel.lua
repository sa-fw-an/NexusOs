-- The wheel turns what is under the pointer, also when that came there by itself: a window that opens, or a desktop that
-- comes, under a pointer that rests. Hyprland tells a program about the pointer only when it moves; until then every notch
-- went to the program that had it last. Here the pointer is set to the place where it already is.
-- Only when the window under it has the keyboard anyway: otherwise Hyprland (the window under the pointer gets the
-- keyboard) would take the letters away from the window that has just opened somewhere else.
NXWHEEL = NXWHEEL or {}
local gen = 0

local function over(w, p) return p.x >= w.at.x and p.x < w.at.x + w.size.x and p.y >= w.at.y and p.y < w.at.y + w.size.y end
function NXWHEEL.look()
    local p, w = hl.get_cursor_pos(), hl.get_active_window()
    if not p or not w or not w.mapped or not over(w, p) or (w.fullscreen or 0) == 2 then return end       -- full screen: games hold the pointer
    local ws = w.workspace and w.workspace.id
    for _, l in ipairs(hl.get_layers() or {}) do if l.mapped and l.keyboard_interactivity == 1 then return end end      -- 1: takes every key, stays in front
    for _, o in ipairs(hl.get_windows() or {}) do       -- another one that may lie in front of it here
        if o.address ~= w.address and o.mapped and over(o, p) and (o.pinned or (o.workspace and o.workspace.id == ws and o.address ~= NXWHEEL.new and w.address ~= NXWHEEL.new)) then return end
    end
    hl.dispatch(hl.dsp.cursor.move({ x = p.x, y = p.y }))
end
function NXWHEEL.soon(w)
    NXWHEEL.new = w and w.address or nil        -- just opened: it is in front
    gen = gen + 1
    local g = gen
    for _, ms in ipairs({ 120, 500 }) do        -- when it stands in its place (cascade), and when the slide is over
        hl.timer(function() if g == gen then pcall(NXWHEEL.look) end end, { timeout = ms, type = "oneshot" })
    end
end

if not NXWHEEL.hooked then      -- through NXWHEEL, so running this file again adds no second one
    NXWHEEL.hooked = true
    hl.on("window.open", function(w) if w then NXWHEEL.soon(w) end end)
    hl.on("workspace.active", function() NXWHEEL.soon() end)
end
