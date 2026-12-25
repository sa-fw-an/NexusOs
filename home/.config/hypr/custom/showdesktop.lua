-- show desktop (SUPER+ALT+D, the desktop's right-click menu, ~/.local/bin/nexus-show-desktop).
-- Every screen switches to an empty workspace and back, so no window is moved, minimized or resized: position,
-- stacking, tiling and maximize are the same afterwards. The empty workspace is called "nx-desktop-<n>", where n is
-- the desktop to go back to: the way back survives a config reload.
-- Opening or switching to a window ends it, like macOS (NXDESK.leave: custom/minimize.lua and Mission call it too).
NXDESK = NXDESK or {}
local PREFIX = "nx-desktop-"

local function origin(ws)
    local n = ws and type(ws.name) == "string" and ws.name:match("^" .. PREFIX:gsub("%-", "%%-") .. "(%d+)$")
    return n and tonumber(n) or nil
end

local still = require("custom.still")

-- run fn(monitor) for every screen, then give the focus back to the screen that had it
local function each_monitor(fn)
    local mons = hl.get_monitors() or {}
    local cur = hl.get_active_monitor()
    for _, m in ipairs(mons) do
        if m.enabled ~= false and not m.is_mirror then
            if #mons > 1 then hl.dispatch(hl.dsp.focus({ monitor = m.name })) end
            fn(m)
        end
    end
    if #mons > 1 and cur then hl.dispatch(hl.dsp.focus({ monitor = cur.name })) end
end

function NXDESK.shown()
    for _, m in ipairs(hl.get_monitors() or {}) do
        if origin(m.active_workspace) then return true end
    end
    return false
end

-- The windows go down and come back up from there, the way they went. Hyprland takes the direction from the numbers of the
-- two desktops; this one has a name and no number, so they left to the right and came back from the left.
local function moving(style, fn)
    for _, a in ipairs(NX_ANIMS or {}) do
        if a.leaf == "workspaces" then
            local spec = {}
            for k, v in pairs(a) do spec[k] = v end
            spec.speed, spec.style = a.speed * (NX_ANIM_SCALE or 1), style
            hl.animation(spec)
        end
    end
    local ok, res = pcall(fn)
    if NX_ANIM_APPLY then NX_ANIM_APPLY(NX_ANIM_SCALE or 1) end
    if not ok then error(res, 0) end
    return res
end

local function show()
    if NXDESK.shown() then return end
    local w = hl.get_active_window()
    NXDESK.window = w and w.address or nil
    each_monitor(function(m)
        local sp = m.active_special_workspace
        if sp and sp.name then hl.dispatch(hl.dsp.workspace.toggle_special((sp.name:gsub("^special:", "")))) end
        local ws = m.active_workspace
        if ws and ws.id and ws.id > 0 then
            hl.dispatch(hl.dsp.focus({ workspace = "name:" .. PREFIX .. ws.id, on_current_monitor = true }))
        end
    end)
end
function NXDESK.show() return moving("slidevert top", function() return still(show) end) end

-- back to the real desktops; does nothing while the desktop is not shown
local function leave()
    each_monitor(function(m)
        local n = origin(m.active_workspace)
        if n then hl.dispatch(hl.dsp.focus({ workspace = n, on_current_monitor = true })) end
    end)
    local a, w = NXDESK.window, hl.get_active_window()
    NXDESK.window = nil
    if a and hl.get_window("address:" .. a) and not (w and w.address == a) then
        hl.dispatch(hl.dsp.focus({ window = "address:" .. a }))
    end
    return true
end
function NXDESK.leave()
    if not NXDESK.shown() then return false end
    return moving("slidevert bottom", function() return still(leave) end)
end

function NXDESK.toggle()
    if not NXDESK.leave() then NXDESK.show() end
end

-- a window that opens while the desktop is shown goes to the real desktop, and the others come back with it
function NXDESK.on_open(w)
    local n = w and origin(w.workspace)
    if not n then return end
    local target = "address:" .. w.address
    hl.dispatch(hl.dsp.window.move({ workspace = n, follow = false, window = target }))
    NXDESK.leave()
    still(function() hl.dispatch(hl.dsp.focus({ window = target })) end)
end
if not NXDESK.hooked then
    NXDESK.hooked = true
    hl.on("window.open", function(w) return NXDESK.on_open(w) end)
end

hl.bind("SUPER + ALT + D", function() NXDESK.toggle() end, { description = "Show desktop" })
