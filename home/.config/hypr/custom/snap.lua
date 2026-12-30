-- Windows 11-style window snapping (overlay: ~/.config/quickshell/mission/snap).
-- Loaded from custom/keybinds.lua.
--
-- * Drag a window by its title bar (or SUPER+drag) to a screen edge: left/right = halves,
--   corners = quarters, top edge = maximize. Drag to the top centre for the Snap layouts panel and
--   drop the window on a zone. A snapped window dragged away gets its previous size back.
-- * SUPER+Left/Right/Up/Down snap like Windows (halves, quarters, maximize, restore/minimize).
--   Focus in a direction moved from SUPER+arrows to SUPER+ALT+arrows.
-- * SUPER+Z opens the Snap layouts picker for the active window.
--   While windows tile, the arrows move the focus and SUPER+Z turns the split.
-- * ALT+Space or a right-click on the title bar opens the window menu.
-- * The edge between snapped windows moves both sides when one of them is resized (the plugin does it).
--
-- The snapdrag plugin (~/.cache/nexus/hp/snapdrag) reports drags on socket2 (Hyprland has no drag
-- events); the overlay draws previews and places windows with hl.plugin.snapdrag.place().
-- Everything is event driven: nothing runs while no window is being dragged.
local HOMEDIR = os.getenv("HOME")

pcall(hl.plugin.load, HOMEDIR .. "/.local/lib/hypr/libsnapdrag.so")

-- the overlay animates itself; opaque panels, no compositor blur (no glass)
hl.layer_rule({ match = { namespace = "^snap$" }, no_anim = true })

-- active window -> overlay:  snap:<kind>,<addr>,<x>,<y>,<w>,<h>,<fullscreen>
local function send(kind)
    return function()
        if NXTILE and NXTILE.key and NXTILE.key((kind:gsub("^key:", ""))) then return end  -- a tile (custom/tiling.lua)
        local w = hl.get_active_window()
        if not w then return end
        hl.dispatch(hl.dsp.event(string.format("snap:%s,%s,%d,%d,%d,%d,%d", kind, w.address,
            math.floor(w.at.x), math.floor(w.at.y), math.floor(w.size.x), math.floor(w.size.y), w.fullscreen or 0)))
    end
end

local arrows = { "Left", "Right", "Up", "Down" }
local dirs = { "l", "r", "u", "d" }
for i, k in ipairs(arrows) do
    hl.unbind("SUPER + " .. k)
    hl.bind("SUPER + " .. k, send("key:" .. k:lower()), { description = "Window: Snap " .. k })
    hl.bind("SUPER + ALT + " .. k, function() NXFRONT.go(dirs[i]) end, { description = "Window: Focus " .. k })
end
hl.bind("SUPER + Z", send("pick"), { description = "Window: Snap layouts" })
hl.bind("ALT + Space", send("menu"), { description = "Window: Menu" })
