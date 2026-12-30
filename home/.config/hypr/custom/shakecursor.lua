-- Shake the pointer and it grows for a moment, so you find it again (macOS: "Shake mouse pointer to locate").
-- Plugin: ~/src/nexus-hyprplugins/shakecursor, rebuilt by nexus-update. Without it the pointer is Hyprland's own.
local lib = os.getenv("HOME") .. "/.local/lib/hypr/"
local so = io.open(lib .. "libshakecursor.so")
if not so then return end
so:close()

-- If Hyprland ended within 10 s of loading the plugin, the marker of that session is still there and the plugin stays
-- off, until it is built again or the marker is deleted. The config runs twice at a login, hence the session's name.
local mark, session = lib .. ".shakecursor-loading", os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or ""
if not hl.plugin.dynamic_cursors then
    local f = io.open(mark)
    local last = f and f:read("a")
    if f then f:close() end
    if last and last ~= session then return end
    f = io.open(mark, "w")
    if f then f:write(session) f:close() end
end
hl.timer(function() os.remove(mark) end, { timeout = 10000, type = "oneshot" })
hl.on("hyprland.shutdown", function() os.remove(mark) end) -- a quick logout is not a crash

pcall(hl.plugin.load, lib .. "libshakecursor.so")

if hl.plugin.dynamic_cursors then
    hl.config({ plugin = { dynamic_cursors = {
        enabled = true,
        mode = "none",          -- no tilting, rotating or stretching
        ignore_warps = false,   -- remote desktop sets the place of the pointer instead of moving it: count that, too. One jump is no shake
        shake = {
            enabled = true,
            threshold = 5.0,    -- about the number of strokes within one second; one fast stroke is 1, there and back 2
            base = 2.5,         -- size when it starts, in times the normal pointer
            speed = 8.0,        -- growth per second while the shaking goes on
            influence = 0.0,    -- the same growth for every shake
            limit = 4.0,        -- largest size, in times the normal pointer
            timeout = 200,      -- ms from the end of a shake until it shrinks
            effects = false,
            ipc = false,
        },
        hyprcursor = {
            enabled = true,     -- a sharp large image from the pointer theme
            nearest = 0,        -- pointers that apps draw themselves are enlarged smoothly, not in blocks
        },
    } } })
end
