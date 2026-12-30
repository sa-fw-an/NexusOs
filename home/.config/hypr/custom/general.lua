

-- some laptops have a keypad on U/I/O/J/K/L/M: with Num Lock on, those keys type digits
hl.config({ input = { numlock_by_default = false } })
hl.config({ input = { touchpad = { natural_scroll = true } } })  -- NexusOS: Mac-style scrolling

-- NexusOS: windows snap to screen edges and each other while dragging; drag keeps the grab point
hl.config({ general = { snap = { enabled = true, window_gap = 12, monitor_gap = 12, respect_gaps = true } } })
do -- the option exists since Hyprland 0.57
    local maj, min = tostring(hl.version and hl.version() or ""):match("(%d+)%.(%d+)")
    if (tonumber(maj) or 0) > 0 or (tonumber(min) or 0) >= 57 then hl.config({ binds = { drag_center_window = false } }) end
end
-- NexusOS: drag any window edge/corner to resize. The strip outside a window that belongs to its edge is as wide as in
-- Windows (8) and near GNOME (10); it lies over the windows behind, and with 15 half of what a cascaded one shows was dead.
hl.config({ general = { resize_on_border = true, extend_border_grab_area = 8, hover_icon_on_border = true } })
require("custom.termbar")
require("custom.animations")
require("custom.darkclose")   -- no closing animation while every screen is off
-- calmer touchpad scrolling
hl.config({ input = { touchpad = { scroll_factor = 0.5 } } })
require("custom.fullscreen")  -- macOS-style fullscreen spaces (several apps fullscreen at once)
require("custom.keepmax")     -- several maximised windows on one desktop
require("custom.front")       -- a chosen maximised window comes to the front

-- compositor background = average colour of the boot splash background,
-- so even Hyprland's very first frame blends with the splash
do
    local ok, f = pcall(io.open, "/var/lib/nexus-splash/assets/avg-color", "r")
    if ok and f then
        local c = f:read("*l"); f:close()
        if c and c:match("^%x%x%x%x%x%x$") then
            hl.config({ misc = { background_color = "rgba(" .. c .. "FF)" } })
        end
    end
end

-- external displays (hotplug, docked lid mode, Settings → Displays arrangement)
require("custom.displays")

-- no automatic reload when a config file changes. Settings applies changes live
-- (hyprctl eval); a full reload re-lays out every screen and the wallpaper. Use hyprctl reload by hand.
hl.config({ misc = { disable_autoreload = true } })
-- nexus-no-dim: no dimming of inactive windows. The hyprbars title bar is not dimmed by Hyprland, so a dimmed
-- window showed a seam between bar and content (visible in light mode); every window stays one flat surface,
-- like Settings (DESIGN.md "Windows").
hl.config({ decoration = { dim_inactive = false } })
-- cascade new floating windows instead of stacking them exactly on top of each other
require("custom.cascade")
-- client-side minimize buttons (GTK/libadwaita) work like SUPER+CTRL+H (xdgminimize plugin + window.minimize handler)
require("custom.minimize")
pcall(require, "custom.shakecursor")  -- shake the pointer to find it
pcall(require, "custom.session")  -- the list for "Reopen windows after a restart" (off by default)
