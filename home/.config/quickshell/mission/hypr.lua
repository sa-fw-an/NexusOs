-- NexusOS Mission Control: Hyprland side, shared by every desktop profile.
-- Load with:  dofile(os.getenv("HOME") .. "/.config/quickshell/mission/hypr.lua").setup({ ... })
--
-- Talks to the Quickshell overlay through custom events on Hyprland's event socket (socket2):
-- instant, no process spawn, fast enough to stream gesture progress.
--   mc:toggle | mc:open | mc:close
--   mc:begin, mc:update:<accumulated dy>, mc:end:<cancelled>   (finger tracking)
local M = {}

local function mc(ev) return hl.dsp.event("mc:" .. ev) end
M.toggle = mc("toggle")

-- Gesture action that streams finger tracking to the overlay (used by setup and by NexusOS Settings,
-- which re-assigns the Mission Control finger count live).
function M.tracking()
    local dy = 0
    return {
        start = function(e, event)     -- event: "down" when only an open Mission Control follows the fingers
            dy = 0
            hl.dispatch(mc(event == "down" and "down" or "begin"))
        end,
        update = function(e)
            if e.delta then
                -- finger up = negative; natural scrolling turns only scrolling round, never gestures
                dy = dy + e.delta.y / (NXG and NXG.gain or 1)   -- tenths of a millimetre (custom/gestures.lua)
                hl.dispatch(mc(string.format("update:%.2f", dy)))
            end
        end,
        finish = function(e)
            hl.dispatch(mc("end:" .. tostring(e.cancelled == true)))
        end,
    }
end

-- opts.fingers        finger counts that track vertically (up opens, down closes). default {3, 4}
-- opts.unset_gestures {{fingers, "up"}, ...} existing gestures to remove first (must exist)
-- opts.unbind         keys to unbind first (must be bound)
-- opts.keys           keys that toggle Mission Control
function M.setup(opts)
    opts = opts or {}

    -- idempotent: live profile switches re-run startup hooks
    hl.on("hyprland.start", function()
        hl.exec_cmd(os.getenv("HOME") .. "/.config/quickshell/mission/start.sh")
    end)

    hl.layer_rule({ match = { namespace = "^mission$" }, no_anim = true })

    for _, g in ipairs(opts.unset_gestures or {}) do
        hl.gesture({ fingers = g[1], direction = g[2], action = "unset" })
    end

    local tracking = M.tracking()
    for _, f in ipairs(opts.fingers or { 3, 4 }) do
        hl.gesture({ fingers = f, direction = "vertical", action = tracking })
    end

    for _, k in ipairs(opts.unbind or {}) do hl.unbind(k) end
    for _, k in ipairs(opts.keys or {}) do
        hl.bind(k, mc("toggle"), { description = "Mission Control" })
    end
end

-- ALT+Tab window switcher on the Mission Control view (Windows/macOS style):
-- ALT+Tab opens it with the previous window selected, Tab / Shift+Tab step while ALT is held,
-- releasing ALT switches (restoring minimized windows), Escape cancels. A quick tap = instant switch.
-- ALT+` does the same among the windows of the app in use, on every desktop and screen.
function M.switcher()
    -- Releasing Alt commits. Release binds don't fire for a modifier that was pressed before the
    -- submap was entered, so a 10 ms timer polls hl.is_key_down while the switcher is active.
    local poll = nil
    local function altDown() return hl.is_key_down("Alt_L") or hl.is_key_down("Alt_R") end
    local function stop()
        if poll then poll:set_enabled(false) end
    end
    local function leave(ev)
        stop()
        hl.dispatch(mc(ev))
        hl.dispatch(hl.dsp.submap("reset"))
    end
    local function enter(ev)
        return function()
            hl.dispatch(mc(ev))
            hl.dispatch(hl.dsp.submap("mcswitch"))
            if not poll then
                poll = hl.timer(function()
                    if not altDown() then leave("switch:commit") end
                end, { timeout = 10, type = "repeat" })
            else
                poll:set_enabled(true)
            end
        end
    end
    hl.bind("ALT + Tab", enter("switch:next"), { description = "Switch windows" })
    hl.bind("ALT + SHIFT + Tab", enter("switch:prev"), { description = "Switch windows (back)" })
    -- the key above Tab, by its place: ` on a US keyboard, ^ on a German one (GNOME: Above_Tab)
    hl.bind("ALT + code:49", enter("switch:app:next"), { description = "Switch windows of the same app" })
    hl.bind("ALT + SHIFT + code:49", enter("switch:app:prev"), { description = "Switch windows of the same app (back)" })
    hl.define_submap("mcswitch", function()
        hl.bind("ALT + code:49", mc("switch:app:next"), { repeating = true })
        hl.bind("ALT + SHIFT + code:49", mc("switch:app:prev"), { repeating = true })
        hl.bind("ALT + Tab", mc("switch:next"), { repeating = true })
        hl.bind("ALT + SHIFT + Tab", mc("switch:prev"), { repeating = true })
        hl.bind("ALT + Escape", function() leave("switch:cancel") end)
        hl.bind("Escape", function() leave("switch:cancel") end)
    end)
end

return M
