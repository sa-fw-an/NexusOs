-- NexusOS: the minimize button of apps that draw their own header (GTK/libadwaita, Chromium CSD) works like
-- SUPER+H and the termbar's minimize: the window goes to special:minimized.
-- Hyprland itself neither offers minimize to xdg apps nor handles their request; the xdgminimize plugin
-- (~/src/nexus-hyprplugins/xdgminimize, rebuilt by nexus-update) advertises the capability and forwards
-- xdg_toplevel.set_minimized to the `window.minimize` event handled here.
local so = os.getenv("HOME") .. "/.local/lib/hypr/libxdgminimize.so"
pcall(hl.plugin.load, so)

hl.on("window.minimize", function(w, minimized)
    if not w or minimized == false then return end
    local ws = w.workspace
    if ws and ws.name == "special:minimized" then return end
    hl.dispatch(hl.dsp.window.move({ workspace = "special:minimized", follow = false, window = "address:" .. w.address }))
end)
