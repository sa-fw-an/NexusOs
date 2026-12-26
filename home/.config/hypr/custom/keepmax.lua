-- Several windows of one desktop can be maximised, as on Windows, KDE and GNOME.  Loaded from custom/general.lua.
--
-- Hyprland keeps one maximised window per desktop: maximising a second one puts the first back to its small size, and it
-- was still small when you went back to it. Here a window that lost its place that way is remembered, and is maximised
-- again when it gets the focus, or when the window that took its place is made small.
--   * you made it small yourself (button, double click, drag, snap): it is forgotten
--   * real full screen is left to custom/fullscreen.lua
NXMAX = NXMAX or { want = {} }     -- want: address -> order in which the windows were last maximised
NXMAX.n = NXMAX.n or 0

local function get(a) return a and hl.get_window("address:" .. a) end
local function mode(w) return w.fullscreen or 0 end
local function desk(w)             -- its desktop; nil for the minimised and other special ones
    local ws = w and w.workspace
    if ws and ws.id and ws.id > 0 and not ws.special then return ws.id end
end
local function holder(id, but)     -- another window of this desktop that is maximised or full screen
    for _, o in ipairs(hl.get_workspace_windows(id) or {}) do
        if o.address ~= but and o.mapped and mode(o) ~= 0 then return o end
    end
end

local function maximise(a)         -- at once: growing again at every switch would only be in the way
    hl.animation({ leaf = "windowsMove", enabled = false })
    pcall(function()
        hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "set", window = "address:" .. a }))
    end)
    if NX_ANIM_APPLY then NX_ANIM_APPLY(NX_ANIM_SCALE or 1) else hl.animation({ leaf = "windowsMove", enabled = true, speed = 4, bezier = "default" }) end
end

function NXMAX.focused(a)          -- a remembered window got the focus
    local w = get(a)
    local id = w and w.mapped and NXMAX.want[a] and desk(w)
    if not id or mode(w) ~= 0 then return end
    local h = holder(id, a)
    if h and mode(h) & 2 ~= 0 then return end
    maximise(a)
end

function NXMAX.changed(a, own)     -- a window was maximised or made small; own: it had the focus, so the user did it
    local w = get(a)
    local id = w and w.mapped and desk(w)
    if not id or mode(w) & 2 ~= 0 then return end
    if mode(w) == 1 then
        NXMAX.n = NXMAX.n + 1
        NXMAX.want[a] = NXMAX.n
        return
    end
    if not NXMAX.want[a] or not own then return end            -- another one took its place: stay remembered
    NXMAX.want[a] = nil                                        -- the user made it small
    local best
    for _, o in ipairs(hl.get_workspace_windows(id) or {}) do
        local n = o.mapped and NXMAX.want[o.address]
        if n and (not best or n > NXMAX.want[best]) then best = o.address end
    end
    if not best then return end
    maximise(best)                                             -- the one it had covered fills the screen behind it again
    hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = "address:" .. a }))
end

function NXMAX.later(fn, a, own) hl.timer(function() pcall(NXMAX[fn], a, own) end, { timeout = 1, type = "oneshot" }) end

if not NXMAX.hooked then
    NXMAX.hooked = true
    hl.on("window.fullscreen", function(w)
        if not w then return end
        local f = hl.get_active_window()
        NXMAX.later("changed", w.address, f ~= nil and f.address == w.address)
    end)
    hl.on("window.active", function(w) if w and NXMAX.want[w.address] then NXMAX.later("focused", w.address) end end)
    hl.on("window.close", function(w) if w then NXMAX.want[w.address] = nil end end)
end
for _, w in ipairs(hl.get_windows() or {}) do                  -- those maximised already
    if w.mapped and mode(w) == 1 and not NXMAX.want[w.address] then NXMAX.n = NXMAX.n + 1; NXMAX.want[w.address] = NXMAX.n end
end
