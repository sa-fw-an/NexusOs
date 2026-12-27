-- The window you choose comes to the front, also when it is maximised.  Loaded from custom/general.lua.
--
-- Hyprland draws every small window that was brought forward above the maximised one, and goes on doing so after a click
-- into the maximised one: that got the keyboard but stayed covered. Here the small ones go behind it, as on Windows,
-- KDE and GNOME, and keep their order among themselves.
--   * pinned windows (picture-in-picture) and dialogs stay in front
--   * only a click or a real choice counts; the pointer passing over a window changes nothing
--   * a click on the title bar is the plugin's (hyprbars, barDeco.cpp): it never gets here
NXFRONT = NXFRONT or {}

local function mode(w) return w.fullscreen or 0 end
local function dialog(w) return NXWM and NXWM.has_tag and NXWM.has_tag(w, "nx-modal") end

function NXFRONT.settle()
    local w = hl.get_active_window()
    local ws = w and w.mapped and w.workspace
    if not ws then return end
    local all, at, holder = {}, nil, nil               -- from the back to the front
    for _, o in ipairs(hl.get_windows() or {}) do
        if o.mapped and o.workspace and o.workspace.id == ws.id then
            all[#all + 1] = o
            if o.address == w.address then at = #all end
            if mode(o) ~= 0 then holder = #all end
        end
    end
    if not at or not holder then return end
    if at ~= holder then                               -- a small one that is drawn in front: let it count as in front
        if at < holder and w.floating and w.allowed_over_fullscreen then
            hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = "address:" .. w.address }))
        end
        return
    end
    for i = at - 1, 1, -1 do                           -- chosen after these, but covered by them
        local o = all[i]
        if o.floating and o.allowed_over_fullscreen and not o.pinned and not dialog(o) then
            hl.dispatch(hl.dsp.window.alter_zorder({ mode = "bottom", window = "address:" .. o.address }))
        end
    end
end

local function soon() hl.timer(function() pcall(NXFRONT.settle) end, { timeout = 1, type = "oneshot" }) end
NXFRONT.soon = soon

-- the window in that direction, chosen with the keyboard: Hyprland gives it the keys and leaves it covered
function NXFRONT.go(direction)
    hl.dispatch(hl.dsp.focus({ direction = direction }))
    hl.dispatch(hl.dsp.window.bring_to_top())
end

if not NXFRONT.hooked then
    NXFRONT.hooked = true
    hl.on("window.active", function(w) if w then NXFRONT.soon() end end)
end
for _, b in ipairs({ "mouse:272", "mouse:273", "mouse:274" }) do       -- Hyprland raises the clicked window right after this
    hl.bind(b, function() NXFRONT.soon() end, { non_consuming = true })
end
