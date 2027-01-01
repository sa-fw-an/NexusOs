-- What general.lua of the hyprland folder does not have: the parts with code of their own.
require("custom.termbar")
require("custom.darkclose")   -- no closing animation while every screen is off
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

-- cascade new floating windows instead of stacking them exactly on top of each other
require("custom.cascade")
-- client-side minimize buttons (GTK/libadwaita) work like SUPER+CTRL+H (xdgminimize plugin + window.minimize handler)
require("custom.minimize")
pcall(require, "custom.sizes")        -- a window you resized opens with that size again
pcall(require, "custom.shakecursor")  -- shake the pointer to find it
pcall(require, "custom.session")  -- the list for "Reopen windows after a restart" (off by default)
