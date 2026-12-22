-- NexusOS Snap: Windows 11-style window snapping (overlay: ~/.config/quickshell/snap, `qs -c snap`).
-- Loaded from custom/keybinds.lua.
--
-- * Drag a window by its title bar (or SUPER+drag) to a screen edge: left/right = halves,
--   corners = quarters, top edge = maximize. Drag to the top centre for the Snap layouts panel and
--   drop the window on a zone. A snapped window dragged away gets its previous size back.
-- * SUPER+Left/Right/Up/Down snap like Windows (halves, quarters, maximize, restore/minimize).
--   Focus in a direction moved from SUPER+arrows to SUPER+ALT+arrows.
-- * SUPER+Z opens the Snap layouts picker for the active window.
--
-- The snapdrag plugin (~/.cache/nexus/hp/snapdrag) reports drags on socket2 (Hyprland has no drag
-- events); the overlay draws previews and places windows with hl.plugin.snapdrag.place().
-- Everything is event driven: nothing runs while no window is being dragged.
local HOMEDIR = os.getenv("HOME")

pcall(hl.plugin.load, HOMEDIR .. "/.local/lib/hypr/libsnapdrag.so")

hl.on("hyprland.start", function()
    hl.exec_cmd(HOMEDIR .. "/.config/quickshell/snap/start.sh")
end)

-- the overlay animates itself; opaque panels, no compositor blur (no glass)
hl.layer_rule({ match = { namespace = "^snap$" }, no_anim = true })

-- active window -> overlay:  snap:<kind>,<addr>,<x>,<y>,<w>,<h>,<fullscreen>
local function send(kind)
    return function()
        local w = hl.get_active_window()
        if not w then return end
        hl.dispatch(hl.dsp.event(string.format("snap:%s,%s,%d,%d,%d,%d,%d", kind, w.address,
            w.at.x, w.at.y, w.size.x, w.size.y, w.fullscreen or 0)))
    end
end

local arrows = { "Left", "Right", "Up", "Down" }
local dirs = { "l", "r", "u", "d" }
for i, k in ipairs(arrows) do
    hl.unbind("SUPER + " .. k)
    hl.bind("SUPER + " .. k, send("key:" .. k:lower()), { description = "Window: Snap " .. k })
    hl.bind("SUPER + ALT + " .. k, hl.dsp.focus({ direction = dirs[i] }), { description = "Window: Focus " .. k })
end
hl.bind("SUPER + Z", send("pick"), { description = "Window: Snap layouts" })
