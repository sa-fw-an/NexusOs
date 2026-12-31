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

-- ALT+Tab window switcher (Windows/macOS style): ALT+Tab opens it with the previous window selected, Tab / Shift+Tab step
-- while ALT is held, releasing ALT switches (restoring minimized windows), Escape cancels. A quick tap = instant switch.
-- ALT+` does the same among the windows of the app in use, on every desktop and screen.
--
-- The choice is made and carried out here; the overlay only draws it and never takes the keyboard. Hyprland tells of a key
-- before it hands it on, so the window has the focus before the next letter comes: none is lost or lands in the old one.
--   mc:switch:open:<1 = one app>:<chosen>:<all, most recent first>   mc:switch:at:<chosen>   mc:switch:done | none | cancel
--   mc:switch:close: before open, while a panel has the keyboard: the overlay takes it for a moment, which closes the panel
--   mc:switch:key:<up|down|close>: needs the picture; the overlay answers with MC_SWITCH.at
function M.switcher()
    local S = { on = false, list = {}, at = 1, poll = nil, going = nil, tries = 0 }
    MC_SWITCH = {}

    local function get(a) return a and hl.get_window("address:" .. a) end
    local function altDown() return hl.is_key_down("Alt_L") or hl.is_key_down("Alt_R") end
    local function desk(ws) return ws and (tonumber((ws.name or ""):match("^nx%-desktop%-(%d+)")) or ws.id) or -1 end   -- "show desktop" is on: the one behind it
    local function hereOnly()        -- Settings > Windows: only the windows of this desktop
        local f = io.open(os.getenv("HOME") .. "/.config/nexusos/config.json")
        local t = f and f:read("a") or ""
        if f then f:close() end
        return t:find('"switcherCurrentDesktop"%s*:%s*true') ~= nil
    end
    local function windows(app)
        local here, l, class = desk(hl.get_active_workspace()), {}, nil
        for _, w in ipairs(hl.get_windows() or {}) do
            local ws = w.workspace
            if w.mapped and not w.hidden and ws and ((ws.id or -1) > 0 or ws.name == "special:minimized") then l[#l + 1] = w end
        end
        table.sort(l, function(a, b) return (a.focus_history_id or 1e9) < (b.focus_history_id or 1e9) end)
        local only = not app and hereOnly()
        if app then for _, w in ipairs(l) do if w.workspace.id == here then class = w.class break end end end
        local out = {}
        for _, w in ipairs(l) do
            if (not app or w.class == class) and (not only or w.workspace.id == here) then out[#out + 1] = w end
        end
        return out
    end

    -- focus and raise; the pointer goes along unless it is over the window already
    local function focus(a)
        if NXDESK and NXDESK.leave then NXDESK.leave() end
        local w, c = get(a), hl.get_cursor_pos()
        if not w then return end
        local over = c and c.x >= w.at.x and c.x < w.at.x + w.size.x and c.y >= w.at.y and c.y < w.at.y + w.size.y
        local nw = hl.get_config("cursor.no_warps")
        if over then hl.config({ cursor = { no_warps = true } }) end
        pcall(function()
            if NXWM and NXWM.focus then NXWM.focus(a) else hl.dispatch(hl.dsp.focus({ window = "address:" .. a })) end
            hl.dispatch(hl.dsp.window.bring_to_top())
        end)
        if over then hl.config({ cursor = { no_warps = nw == true or nw == 1 } }) end
    end
    local function active() local w = hl.get_active_window() return w and w.address end
    local function there(a) return active() == a or NXWM and NXWM.has_keys and NXWM.has_keys(a) end      -- or its dialog
    -- a window that comes back from the Dock gets the focus 30 ms later, when its picture is up. A key does not wait for that.
    local function hurry()
        local a = S.going
        if not a or there(a) then S.going = nil return end
        local w, ws = get(a), hl.get_active_workspace()
        if not w or not ws or not (NXMIN and NXMIN.coming and NXMIN.coming[a]) then return end
        if NXMIN.coming[a] == "hidden" then
            for _, t in ipairs({ "+nx-still", "+nx-hid" }) do hl.dispatch(hl.dsp.window.tag({ tag = t, window = "address:" .. a })) end
        end
        hl.dispatch(hl.dsp.window.move({ workspace = ws.id, follow = false, window = "address:" .. a }))
        focus(a)
    end
    -- a panel that still holds the keyboard makes Hyprland refuse the focus: again until the window has it
    local function go(a)
        local w = get(a)
        if not w then return end
        S.going, S.tries = a, 0
        if w.workspace and w.workspace.name == "special:minimized" then
            if not (NXMIN and NXMIN.restore) then
                hl.dispatch(hl.dsp.window.move({ workspace = hl.get_active_workspace().id, follow = false, window = "address:" .. a }))
                focus(a)
            else NXMIN.restore(a) end
        else focus(a) end
        if there(a) then S.going = nil return end
        S.again:set_enabled(true)
    end
    S.again = hl.timer(function()
        S.tries = S.tries + 1
        local a = S.going
        if not a or S.on or S.tries > 250 or there(a) or not get(a) then S.going = nil; S.again:set_enabled(false) return end
        if not (NXMIN and NXMIN.coming and NXMIN.coming[a]) then focus(a) end
    end, { timeout = 4, type = "repeat" })
    S.again:set_enabled(false)

    local function chosen() return S.list[S.at] end
    -- the config was loaded again while Alt was down: nobody else would give the keys back
    function S.free()
        if hl.get_current_submap() ~= "mcswitch" then return end
        hl.dispatch(hl.dsp.submap("reset"))
        hl.dispatch(mc("switch:cancel"))
    end
    hl.timer(function() if not S.on then S.free() end end, { timeout = 1, type = "oneshot" })
    local function panel()           -- Spotlight, a menu, a sidebar: they ask for the keyboard while they are open (1 = always, 2 = when clicked)
        for _, l in ipairs(hl.get_layers() or {}) do
            local k = l.mapped and l.namespace ~= "mission" and l.keyboard_interactivity or 0
            if k == 1 or k == 2 and l.namespace ~= "quickshell:overlay" then return true end      -- its pinned widgets have 2 all day
        end
    end
    local function leave()
        S.on = false
        S.poll:set_enabled(false)
        if hl.get_current_submap() == "mcswitch" then hl.dispatch(hl.dsp.submap("reset")) end      -- not the one of the lock screen
    end
    local function commit()
        if not S.on then return S.free() end
        leave()
        while #S.list > 0 and not get(chosen()) do       -- closed meanwhile: its neighbour
            table.remove(S.list, S.at)
            S.at = math.max(1, math.min(S.at, #S.list))
        end
        if #S.list == 0 then hl.dispatch(mc("switch:none")) return end
        go(chosen())
        hl.dispatch(mc("switch:done"))
    end
    local function cancel()
        if not S.on then return S.free() end
        leave()
        hl.dispatch(mc("switch:cancel"))
    end
    local function to(i)
        if #S.list == 0 then return end
        S.at = (i - 1) % #S.list + 1
        hl.dispatch(mc("switch:at:" .. chosen()))
    end
    local function step(d) return function() to(S.at + d) end end
    MC_SWITCH.commit, MC_SWITCH.cancel = commit, cancel
    function MC_SWITCH.at(a) for i, x in ipairs(S.list) do if x == a then S.at = i end end end      -- chosen with the pointer

    -- Release binds don't fire for a modifier that was pressed before the submap was entered. The key's own event comes at
    -- once; the timer is for an Alt that sits on another key.
    S.poll = hl.timer(function() if not altDown() then commit() end end, { timeout = 10, type = "repeat" })
    S.poll:set_enabled(false)
    pcall(hl.on, "input.keyboard.key", function(code, _, state)
        if state == 1 then
            if S.going then hurry() end
        elseif S.on and (code == 64 or code == 108) and not hl.is_key_down(code == 64 and "Alt_R" or "Alt_L") then commit() end
    end)

    local function enter(d, app)
        return function()
            local l = windows(app)
            S.on, S.going, S.list, S.at = true, nil, {}, 1
            for i, w in ipairs(l) do S.list[i] = w.address end
            -- the previous window; when nothing on this desktop has the focus, the most recent one
            if #l > 1 and l[1].focus_history_id == 0 then S.at = d > 0 and 2 or #l end
            if panel() then hl.dispatch(mc("switch:close")) end
            hl.dispatch(mc("switch:open:" .. (app and 1 or 0) .. ":" .. (chosen() or "") .. ":" .. table.concat(S.list, ",")))
            hl.dispatch(hl.dsp.submap("mcswitch"))
            S.poll:set_enabled(true)
        end
    end
    hl.bind("ALT + Tab", enter(1), { description = "Switch windows" })
    hl.bind("ALT + SHIFT + Tab", enter(-1), { description = "Switch windows (back)" })
    -- the key above Tab, by its place: ` on a US keyboard, ^ on a German one (GNOME: Above_Tab)
    hl.bind("ALT + code:49", enter(1, true), { description = "Switch windows of the same app" })
    hl.bind("ALT + SHIFT + code:49", enter(-1, true), { description = "Switch windows of the same app (back)" })
    hl.define_submap("mcswitch", function()
        for _, k in ipairs({ "code:49", "Tab" }) do
            hl.bind("ALT + " .. k, step(1), { repeating = true })
            hl.bind("ALT + SHIFT + " .. k, step(-1), { repeating = true })
        end
        local any, held = { ignore_mods = true }, { ignore_mods = true, repeating = true }
        hl.bind("Right", step(1), held)
        hl.bind("Left", step(-1), held)
        hl.bind("Up", mc("switch:key:up"), held)
        hl.bind("Down", mc("switch:key:down"), held)
        hl.bind("Home", function() to(1) end, any)
        hl.bind("End", function() to(#S.list) end, any)
        hl.bind("Delete", mc("switch:key:close"), any)
        hl.bind("Return", commit, any)
        hl.bind("KP_Enter", commit, any)
        hl.bind("Escape", cancel, any)
        hl.bind("catchall", function() end, any)         -- nothing else goes to the window behind
    end)
end

return M
