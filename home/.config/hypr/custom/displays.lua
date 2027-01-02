-- NexusOS Displays: hotplug, docked (lid closed) mode and the Settings → Displays arrangement.
-- Static runtime, safe to keep across updates. Everything is exposed through the global table NXD.
--
-- * A newly connected display turns on at its preferred mode, placed to the right of the others,
--   and a "Display connected" notification offers to open Display settings.
-- * Lid closed with an external display connected = the built-in panel turns off (clamshell);
--   lid closed without one = the panel only blanks (DPMS). The lid never suspends (server mode).
-- * What the user arranges in Settings is saved in custom/displays-ui.lua (generated), keyed by
--   monitor description (make model serial), so a monitor keeps its place whichever port it uses.
--   Each set of connected displays has its own layout (join / mirror / single, positions, primary).
-- * Remote Desktop outputs (RDP-1, RDP-2, ...) are managed by the RDP server: never touched here.

NXD = {
    state = { monitors = {}, layouts = {} }, -- replaced by custom/displays-ui.lua
    lid_closed = false,
    ready = false,      -- no notifications during startup
    sig = nil,          -- connected set last handled
    gen = 0,
    seen = {},          -- connector -> description of what was connected then
    ws_home = {},       -- workspace id -> key of the display it belongs on
    pos = {},           -- key -> where a display without a saved layout was last
}

local UI_FILE = HOME .. "/.config/hypr/custom/displays-ui.lua"
local NOTIFY = HOME .. "/.config/hypr/custom/scripts/display-connected.sh"

-- The colour profile of a display. Hyprland keeps the old one when a rule names none, so after one was in use "none" is plain sRGB
-- until the next start. A file that is gone counts as none.
local iccs, SRGB = {}, "/usr/share/color/icc/colord/sRGB.icc"
function NXD.icc(key, path)
    local function there(p) local f = p and p ~= "" and io.open(p); if f then f:close() end; return f and p or nil end
    local use = there(path)
    if use then iccs[key] = true end
    return use or iccs[key] and there(SRGB) or nil
end
function NXD.is_internal(name)
    return name:match("^eDP") ~= nil or name:match("^LVDS") ~= nil or name:match("^DSI") ~= nil
end
function NXD.is_virtual(name)
    -- Remote Desktop outputs, and Hyprland's placeholder while no display is connected
    return name:match("^RDP%-%d+$") ~= nil or name == "FALLBACK"
end

local function shq(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

-- Connected (physical) displays with their stable keys. Keys are the description unless it is empty
-- or shared by two connected monitors (identical models without serials), then the connector name.
function NXD.connected()
    local out, count = {}, {}
    local ok, list = pcall(hl.get_monitors, { all = true })
    if not ok or not list then return out end
    for _, m in ipairs(list) do
        if not NXD.is_virtual(m.name) then
            local d = m.description or ""
            if d ~= "" then count[d] = (count[d] or 0) + 1 end
            out[#out + 1] = { m = m, name = m.name, desc = d, internal = NXD.is_internal(m.name) }
        end
    end
    for _, e in ipairs(out) do
        if e.desc ~= "" and count[e.desc] == 1 then
            e.key, e.sel = e.desc, "desc:" .. e.desc
        else
            e.key, e.sel = e.name, e.name
        end
    end
    table.sort(out, function(a, b) return a.key < b.key end)
    return out
end

function NXD.set_key(list)
    local keys = {}
    for _, e in ipairs(list) do keys[#keys + 1] = e.key end
    return table.concat(keys, "|")
end

-- Scale for a display without saved settings: Hyprland's "auto" (from the static rule) unless the
-- display reports no physical size (projectors, some TVs, virtual outputs), then 100%. The built-in panel: 100%,
-- "auto" from 192 dpi.
local function default_scale(e)
    if (e.m.physical_width or 0) <= 0 then return 1 end
    if e.internal then return e.m.width / (e.m.physical_width / 25.4) < 192 and 1 or "auto" end
    return (e.m.scale and e.m.scale > 0) and e.m.scale or "auto"
end
NXD.default_scale = default_scale

-- on, but without a picture: no mode worked (a dock or cable that needs longer, a monitor that is still waking up)
local function dark(m) return m.enabled ~= false and ((m.width or 0) < 1 or (m.height or 0) < 1) end

local function logical_w(m)
    local w, h = m.width or 0, m.height or 0
    if (m.transform or 0) % 2 == 1 then w = h end
    return math.floor(w / ((m.scale and m.scale > 0) and m.scale or 1) + 0.5)
end

-- Rules for every connected display. opts.layout / opts.monitors override the saved ones (preview).
function NXD.plan(list, opts)
    opts = opts or {}
    local st = NXD.state or {}
    local setkey = NXD.set_key(list)
    local lay = opts.layout or (st.layouts or {})[setkey]
    local per = {}
    for k, v in pairs(st.monitors or {}) do per[k] = v end
    for k, v in pairs(opts.monitors or {}) do per[k] = v end
    local prev = opts.previous or {}

    local by_key = {}
    for _, e in ipairs(list) do by_key[e.key] = e end

    local rules = {}
    if lay then
        local mode = lay.mode or "join"
        local source = by_key[lay.source or ""] and lay.source or nil
        if mode == "mirror" and not source then
            for _, e in ipairs(list) do if e.internal then source = e.key end end
            source = source or (list[1] and list[1].key)
        end
        local single = by_key[lay.single or ""] and lay.single or nil
        if mode == "single" and not single then mode = "join" end
        for _, e in ipairs(list) do
            local s = per[e.key] or {}
            local p = (lay.pos or {})[e.key]
            local r = {
                output = e.sel,
                mode = s.mode or "preferred",
                scale = s.scale or default_scale(e),
                transform = s.transform or 0,
                vrr = s.vrr,
                icc = NXD.icc(e.key, s.icc),
                position = p and string.format("%dx%d", math.floor(p.x or p[1] or 0), math.floor(p.y or p[2] or 0)) or "auto",
                mirror = "",
                disabled = false,
            }
            if mode == "single" then
                r.disabled = (e.key ~= single)
            elseif mode == "mirror" then
                if e.key ~= source then r.mirror = by_key[source].name end
            else
                r.disabled = (lay.off or {})[e.key] == true
            end
            rules[#rules + 1] = { e = e, r = r }
        end
    else
        -- No saved layout for this set: keep displays that were already on where they are and
        -- put new ones to the right, top-aligned. Saved per-display settings still apply.
        local right, top, have = 0, nil, false
        for _, e in ipairs(list) do
            if prev[e.name] and e.m.enabled then
                have = true
                right = math.max(right, e.m.x + logical_w(e.m))
                top = top and math.min(top, e.m.y) or e.m.y
            end
        end
        top = top or 0
        local okv, all = pcall(hl.get_monitors)
        for _, e in ipairs(list) do
            local s = per[e.key] or {}
            local r = {
                output = e.sel,
                mode = s.mode or "preferred",
                scale = s.scale or default_scale(e),
                transform = s.transform or 0,
                vrr = s.vrr,
                icc = NXD.icc(e.key, s.icc),
                mirror = "",
                disabled = false,
            }
            local keep = have and prev[e.name] and e.m.enabled and not dark(e.m)      -- a black one has no mode to keep
            if keep then
                r.position = string.format("%dx%d", e.m.x, e.m.y)
                if not s.mode then r.mode = string.format("%dx%d@%.2f", e.m.width, e.m.height, e.m.refresh_rate or 60) end
                if not per[e.key] then r.scale, r.transform = e.internal and default_scale(e) or e.m.scale, e.m.transform or 0 end
                NXD.pos[e.key] = { x = e.m.x, y = e.m.y }
            end
            rules[#rules + 1] = { e = e, r = r, new = not keep }
        end
        -- place new ones (in key order) after the existing ones
        local function free(x0, w)
            for _, m in ipairs(okv and all or {}) do
                local mine = false
                for _, it in ipairs(rules) do mine = mine or (it.new and it.e.name == m.name) end
                if not mine and m.name ~= "FALLBACK" and x0 < m.x + logical_w(m) and m.x < x0 + w then return false end
            end
            return true
        end
        local x = right
        for _, it in ipairs(rules) do
            if it.new then
                -- its final width is known only once the mode is set: use the current one
                local m = it.e.m
                local w = logical_w({ width = m.width, height = m.height, transform = it.r.transform,
                    scale = type(it.r.scale) == "number" and it.r.scale or m.scale })
                local was = NXD.pos[it.e.key]
                if was and free(was.x, w) then      -- the panel after the lid opens: back where it was
                    it.r.position = string.format("%dx%d", was.x, was.y)
                    it.back = true
                else
                    -- beside the real ones; only a Remote Desktop output that is in the way is passed
                    for _, v in ipairs(okv and all or {}) do
                        if NXD.is_virtual(v.name) and v.name ~= "FALLBACK" and not free(x, w) then x = math.max(x, v.x + logical_w(v)) end
                    end
                    it.r.position = string.format("%dx%d", x, top)
                    x = x + w
                end
            end
        end
    end

    -- Docked: lid closed and an external display on = built-in panel off.
    local external_on = false
    for _, it in ipairs(rules) do
        if not it.e.internal and not it.r.disabled then external_on = true end
    end
    if NXD.lid_closed then
        local has_external = false
        for _, it in ipairs(rules) do if not it.e.internal then has_external = true end end
        if has_external then
            if not external_on then
                for _, it in ipairs(rules) do
                    if not it.e.internal then it.r.disabled = false; it.r.mirror = "" end
                end
            end
            for _, it in ipairs(rules) do
                if it.e.internal then it.r.disabled = true end
                -- nothing to mirror while the panel is off
                if it.r.mirror ~= "" and NXD.is_internal(it.r.mirror) then it.r.mirror = "" end
            end
        end
    end
    -- Never leave every display off.
    local any_on = false
    for _, it in ipairs(rules) do if not it.r.disabled then any_on = true end end
    if not any_on and #rules > 0 then
        local pick = rules[1]
        for _, it in ipairs(rules) do if it.e.internal then pick = it end end
        pick.r.disabled = false
        pick.r.mirror = ""
    end
    return rules, lay
end

-- Workspaces go back to their display when it returns (replugged, or lid opened).
-- A workspace's home only changes while its home display is on, so the moves Hyprland
-- makes when a display goes away are not remembered.
function NXD.snapshot_ws()
    local on = {}
    for _, e in ipairs(NXD.connected()) do
        if e.m.enabled then on[e.name] = e.key end
    end
    local on_keys = {}
    for _, k in pairs(on) do on_keys[k] = true end
    local ok, list = pcall(hl.get_workspaces)
    if not ok or not list then return end
    for _, w in ipairs(list) do
        if not w.special and w.id and w.id > 0 and w.monitor then
            local k = on[w.monitor.name]
            local home = NXD.ws_home[w.id]
            if k and (home == nil or on_keys[home]) then NXD.ws_home[w.id] = k end
        end
    end
end

function NXD.restore_ws()
    local name_of_key = {}
    for _, e in ipairs(NXD.connected()) do
        if e.m.enabled then name_of_key[e.key] = e.name end
    end
    local ok, list = pcall(hl.get_workspaces)
    if not ok or not list then return end
    for _, w in ipairs(list) do
        local target = w.id and name_of_key[NXD.ws_home[w.id] or ""]
        -- a desktop the user brought to a Remote Desktop screen stays there (they are looking at it)
        if target and not w.special and w.monitor and w.monitor.name ~= target and not NXD.is_virtual(w.monitor.name) then
            pcall(hl.dispatch, hl.dsp.workspace.move({ workspace = tostring(w.id), monitor = target }))
        end
    end
end

local function later(ms, fn)
    hl.timer(function() pcall(fn) end, { timeout = ms, type = "oneshot" })
end

-- Hyprland tries a display that shows nothing three times, a second apart, and then leaves it black. This goes on: after 3, 6, 12 ...
-- seconds, later once a minute. The same rule again does nothing there, so every other try asks for the fastest mode instead of the
-- wanted one. Rules are read while a display draws: when the black one is the only one, it stays with Hyprland's own three.
local tries, looking = 0, false
function NXD.relight()
    local list, black, on = NXD.connected(), {}, {}
    for _, e in ipairs(list) do
        if dark(e.m) then black[e.name] = true end
        if e.m.enabled then on[e.name] = true end
    end
    if next(black) == nil then
        local lit = tries > 0
        tries = 0
        if lit then NXD.apply({ previous = on }) end      -- the wanted mode and place
        return
    end
    tries = tries + 1
    for _, it in ipairs((NXD.plan(list, { previous = on }))) do
        if black[it.e.name] and not it.r.disabled and it.r.mirror == "" then
            if tries % 2 == 1 then it.r.mode = "highrr" end
            pcall(hl.monitor, it.r)
        end
    end
    NXD.look()
end
function NXD.look()
    if looking then return end
    looking = true
    later(math.min(60, 3 * 2 ^ tries) * 1000, function() looking = false; NXD.relight() end)
end

-- Apply the saved (or given) layout to the connected displays.
function NXD.apply(opts)
    local list = NXD.connected()
    if #list == 0 then return end
    NXD.snapshot_ws()
    local rules, lay = NXD.plan(list, opts)
    -- enable before disable so there is always a screen on
    table.sort(rules, function(a, b) return (a.r.disabled and 1 or 0) < (b.r.disabled and 1 or 0) end)
    for _, it in ipairs(rules) do
        local r = it.r
        if r.disabled then
            pcall(hl.monitor, { output = r.output, disabled = true })
        else
            pcall(hl.monitor, r)
        end
    end
    -- primary display: cursor starts there and notifications show there (the shell reads its own config)
    if lay and lay.primary then
        for _, e in ipairs(list) do
            if e.key == lay.primary then pcall(hl.config, { cursor = { default_monitor = e.name } }) end
        end
    end
    NXD.sig, NXD.seen = NXD.set_key(list), {}
    for _, e in ipairs(list) do NXD.seen[e.name] = e.desc end
    NXD.blank_if_lid_closed()
    later(400, NXD.restore_ws)
    NXD.look()
    return rules, lay
end

-- Lid closed and the panel is the only screen: blank it (DPMS), the system keeps running.
-- input from Remote Desktop must not wake the panel behind a closed lid (misc.*_enables_dpms woke every
-- output, so eDP-1 rendered the whole desktop: GPU +5-7 %). Off while the lid is closed, back on when it opens.
-- No idle blank listener exists (hypridle.conf), so the closed lid is the only DPMS-off source.
-- A flag file keeps the panel on for screenshots until it says "off".
NXD.shotmode_file = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/nexus-shotmode"
function NXD.shotmode() return is_file_exists(NXD.shotmode_file) end
function NXD.input_wake()
    local wake = not NXD.lid_closed
    pcall(hl.config, { misc = { mouse_move_enables_dpms = wake, key_press_enables_dpms = wake } })
end

function NXD.blank_if_lid_closed()
    if not NXD.lid_closed or NXD.shotmode() then return end
    for _, e in ipairs(NXD.connected()) do
        if e.internal and e.m.enabled then
            hl.dispatch(hl.dsp.dpms({ action = "disable", monitor = e.name }))
        end
    end
end

function NXD.has_external()
    for _, e in ipairs(NXD.connected()) do
        if not e.internal then return true end
    end
    return false
end

function NXD.lid(closed)
    NXD.lid_closed = closed
    NXD.input_wake()
    local on = {}       -- what is on now stays where it is (without a saved layout the others were laid out anew)
    for _, e in ipairs(NXD.connected()) do if e.m.enabled then on[e.name] = true end end
    if closed then
        if NXD.has_external() then
            NXD.apply({ previous = on })     -- panel off, externals stay (clamshell)
        else
            NXD.blank_if_lid_closed()
        end
    else
        NXD.apply({ previous = on })         -- panel back on with the saved layout
        later(250, function()
            for _, e in ipairs(NXD.connected()) do
                if e.internal then hl.dispatch(hl.dsp.dpms({ action = "enable", monitor = e.name })) end
            end
        end)
    end
    pcall(NXD.status) -- every lid switch rewrites nexus-displays-status.json (DisplayMode / NightServer read it)
end

local function read_lid()
    local p = io.popen("cat /proc/acpi/button/lid/*/state 2>/dev/null")
    if not p then return false end
    local s = p:read("*a") or ""
    p:close()
    return s:match("closed") ~= nil
end
NXD.read_lid = read_lid

-- Hotplug: monitor.added/removed also fire when a display is switched on/off by a rule,
-- so act only when the set of connected displays really changed (debounced).
-- "Dell Inc. DELL U2720Q 1234ABC" -> "Dell Inc. DELL U2720Q" (no serial)
local function name_of(m)
    local d, serial = m.description or "", m.serial or ""
    if serial ~= "" and d:sub(-#serial) == serial then d = d:sub(1, #d - #serial) end
    d = d:gsub("^%s+", ""):gsub("%s+$", "")
    return d ~= "" and d or m.name
end

-- what the new display does now, for the notification
local function place_of(name, rules, lay)
    local me, others, copied = nil, 0, false
    for _, it in ipairs(rules or {}) do
        copied = copied or it.r.mirror == name
        if it.e.name == name then me = it elseif not it.r.disabled then others = others + 1 end
    end
    if not me then return "" end
    if me.r.disabled then return "It's off, as in the arrangement you saved." end
    if me.r.mirror ~= "" or copied then return "It shows the same as your other display." end
    if others == 0 then return "It's the only display that is on." end
    if lay or me.back then return "It's on, where it was the last time." end
    return "It's on, to the right of your other displays."
end

local function on_change()
    local list = NXD.connected()
    local sig = NXD.set_key(list)
    if sig == NXD.sig then return end
    local before = {}
    for k in string.gmatch(NXD.sig or "", "[^|]+") do before[k] = true end
    -- the key of a display changes when a second one of the same model comes or goes: it was there all the same
    for _, e in ipairs(list) do if NXD.seen[e.name] == e.desc then before[e.key] = true end end
    local prev = {}
    for _, e in ipairs(list) do
        if before[e.key] then prev[e.name] = true end
    end
    local added = {}
    for _, e in ipairs(list) do
        if not before[e.key] and not e.internal then added[#added + 1] = e end
    end
    local rules, lay = NXD.apply({ previous = prev })
    if NXD.ready and #added > 0 then
        local names = {}
        for _, e in ipairs(added) do names[#names + 1] = e.name end
        -- report the resolution once the new mode is up
        hl.timer(function()
            for _, n in ipairs(names) do
                local m = hl.get_monitor(n)
                if m then
                    local black = dark(m)
                    local res = black and "" or string.format("%d×%d", m.width, m.height)
                    local what = black and "It shows no picture yet. NexusOS keeps trying; check that it is switched on and the cable sits well." or place_of(n, rules, lay)
                    hl.exec_cmd(NOTIFY .. " " .. shq(name_of(m)) .. " " .. shq(res) .. " " .. shq(what))
                end
            end
        end, { timeout = 900, type = "oneshot" })
    end
end

local function schedule()
    NXD.gen = NXD.gen + 1
    local g = NXD.gen
    hl.timer(function()
        if g == NXD.gen then
            on_change()
            -- screens changing (e.g. a Remote Desktop screen added/removed) must never
            -- light the laptop panel back up under a closed lid
            hl.timer(function()
                if not NXD.lid_closed and NXD.read_lid() then NXD.lid(true)
                elseif not NXD.has_external() then NXD.blank_if_lid_closed() end
            end, { timeout = 1200, type = "oneshot" })
        end
    end, { timeout = 350, type = "oneshot" })
end

hl.on("monitor.added", schedule)
hl.on("monitor.removed", schedule)
hl.on("hyprland.start", schedule)

-- Status for the Settings app / DisplayMode / NightServer (lid state). Written atomically (tmp + rename).
NXD.status_default = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/nexus-displays-status.json"
function NXD.status(path)
    path = path or NXD.status_default
    local f = io.open(path .. ".tmp", "w")
    if f then
        f:write(string.format('{"lid_closed":%s}', NXD.lid_closed and "true" or "false"))
        f:close()
        os.rename(path .. ".tmp", path)
    end
end

-- Load the saved arrangement, then apply it to what is connected now (after a reload).
NXD.lid_closed = read_lid()
if is_file_exists(UI_FILE) then
    local ok, err = pcall(dofile, UI_FILE)
    if not ok then print("[NXD] displays-ui.lua: " .. tostring(err)) end
end
-- Static rules for displays with saved settings, so they come up right at startup
-- (positions follow once the connected set is known).
for key, s in pairs(NXD.state.monitors or {}) do
    if key:find(" ") then -- a description, not a connector name
        pcall(hl.monitor, { output = "desc:" .. key, mode = s.mode or "preferred", position = "auto",
            scale = s.scale or "auto", transform = s.transform or 0, vrr = s.vrr, icc = NXD.icc(key, s.icc) })
    end
end
do
    local list = NXD.connected()
    if #list > 0 then
        local prev = {}
        for _, e in ipairs(list) do prev[e.name] = true end
        NXD.apply({ previous = prev })
    end
end
hl.timer(function() NXD.ready = true end, { timeout = 8000, type = "oneshot" })
-- Workspace homes change only on workspace / monitor events: snapshot then (coalesced), not on a 3 s timer.
local snap_pending = false
local function snapshot_soon()
    if snap_pending then return end
    snap_pending = true
    hl.timer(function() snap_pending = false; pcall(NXD.snapshot_ws) end, { timeout = 500, type = "oneshot" })
end
-- a new desktop belongs where it was made, not where an earlier one with its number was
hl.on("workspace.created", function(ws) if ws and ws.id then NXD.ws_home[ws.id] = nil end end)
for _, ev in ipairs({ "workspace.created", "workspace.move_to_monitor", "monitor.layout_changed", "monitor.added" }) do
    hl.on(ev, snapshot_soon)
end
later(3000, NXD.snapshot_ws)
later(3000, NXD.status)
-- at startup / after a config load: input wake follows the lid, and a closed lid without an external display
-- starts dark (shotmode excepted)
NXD.input_wake()
later(1500, function() NXD.input_wake(); if not NXD.has_external() then NXD.blank_if_lid_closed() end end)
