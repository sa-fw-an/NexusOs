-- Lock (SUPER+L, SUPER+SHIFT+L). From the key press on no key reaches a window: a submap whose only bind swallows every
-- key is entered in the same moment. The shell leaves it as soon as its lock screen has the keyboard; nexus-lock does so
-- too, in case the shell cannot (else no password could be typed).
-- The shell locks (global shortcut, no program to start); nexus-lock sees to it that a lock comes and stays.
local GUARD = os.getenv("HOME") .. "/.local/bin/nexus-lock"
hl.define_submap("nexus-lock", function()
    -- the lock screen hears that a key is missing: a password without its first letters must not count as a wrong try
    hl.bind("catchall", function() hl.dispatch(hl.dsp.global("quickshell:lockKeyLost")) end, { ignore_mods = true, dont_inhibit = true, locked = true })
end)

-- Until the shell has covered the screen the windows can be read. If it does not say "covered" in time (slow, hangs, died),
-- every screen goes to an empty desktop of its own, 2147483647 - n, and back after the unlock (nexus-lock).
local TOP = 2147483647
local still = require("custom.still")
local function each(fn)
    local cur = hl.get_active_monitor()
    for _, m in ipairs(hl.get_monitors() or {}) do
        if m.enabled ~= false and not m.is_mirror then fn(m, m.active_workspace) end
    end
    if cur then hl.dispatch(hl.dsp.focus({ monitor = cur.name })) end
end
local function go(m, id)
    hl.dispatch(hl.dsp.focus({ monitor = m.name }))
    hl.dispatch(hl.dsp.focus({ workspace = id }))
end
local special = {} -- screen -> the drawer (special workspace) that was open there
function NXLOCKAWAY()
    still(function() each(function(m, ws)
        local sp = m.active_special_workspace
        if sp and sp.name then
            hl.dispatch(hl.dsp.focus({ monitor = m.name }))
            special[m.name] = sp.name:gsub("^special:", "")
            hl.dispatch(hl.dsp.workspace.toggle_special(special[m.name]))
        end
        local n = ws and (tonumber(tostring(ws.name):match("^nx%-desktop%-(%d+)$")) or ws.id)
        if n and n > 0 and n < 1000000 then go(m, TOP - n) end
    end) end)
end
function NXLOCKBACK() -- after the unlock, when the shell that locked is gone; does nothing when all is in place
    still(function() each(function(m, ws) 
        if ws and ws.id and ws.id > 1000000 then
            go(m, TOP - ws.id)
            if special[m.name] then hl.dispatch(hl.dsp.workspace.toggle_special(special[m.name])) end
        end
        special[m.name] = nil
    end) end)
end
local cover
function NXCOVERED(yes)
    if cover then cover:set_enabled(false); cover = nil end
    if not yes then cover = hl.timer(NXLOCKAWAY, { timeout = 500, type = "oneshot" }) end
end

local release, fresh
-- Holds the keys and starts the clock for "covered". nexus-lock calls it as well, for a lock that comes without the key
-- (idle, suspend); within 5 s of the key press that changes nothing: the lock screen may have the keyboard already.
function NXGRAB()
    if fresh then return end
    fresh = hl.timer(function() fresh = nil end, { timeout = 5000, type = "oneshot" })
    NXCOVERED(false)
    hl.dispatch(hl.dsp.submap("nexus-lock"))
    -- way out if no lock screen at all comes up (nexus-lock gives up after 25 s): the keyboard must not stay dead
    if release then release:set_enabled(false) end
    release = hl.timer(function()
        if hl.get_current_submap() == "nexus-lock" then hl.dispatch(hl.dsp.submap("reset")) end
    end, { timeout = 26000, type = "oneshot" })
end
function NXLOCK()
    if fresh then fresh:set_enabled(false); fresh = nil end   -- a new key press always holds
    NXGRAB()
    hl.dispatch(hl.dsp.global("quickshell:lock"))
    hl.exec_cmd(GUARD .. " || loginctl lock-session")   -- (the second only when nexus-lock is missing or broken)
end

for _, key in ipairs({ "SUPER + L", "SUPER + SHIFT + L" }) do
    pcall(hl.unbind, key)
    -- dont_inhibit: a virtual machine or remote desktop window that asks for all shortcuts must not prevent the lock
    hl.bind(key, NXLOCK, { description = "Session: Lock", dont_inhibit = true })
end
-- The same with Ctrl or Alt down as well: a key left on at the on-screen keyboard counts as held, and Super+L did not lock then.
-- (Without a description: the list of shortcuts shows Super+L once. No other shortcut uses these.)
for _, key in ipairs({ "SUPER + CTRL + L", "SUPER + ALT + L", "SUPER + CTRL + ALT + L", "SUPER + CTRL + SHIFT + L", "SUPER + ALT + SHIFT + L", "SUPER + CTRL + ALT + SHIFT + L" }) do
    hl.bind(key, NXLOCK, { dont_inhibit = true })
end
