-- remembers which apps are open, for "Reopen windows after a restart" (Settings > Multitasking).
-- Off by default: nothing is written while ~/.local/state/nexus/session/on is missing. No background program:
-- a list is written a moment after windows change, and ~/.local/bin/nexus-session opens it once at the next start.
-- Only app class, desktop, place and size are kept: no titles, no commands.
-- Design after hypr-session-restore by VX1D (event-driven save after a quiet moment, saving paused while
-- restoring, crash-loop guard) and by UpayanChatterjee (silent placement, late windows matched by class), both MIT.
local DIR = os.getenv("HOME") .. "/.local/state/nexus/session"
local QUIET, AFTER_CLOSE = 3, 20 -- seconds. Shutting down closes every window: the session ends before 20 s are over.

if NXSESSION and NXSESSION.subs then for _, s in ipairs(NXSESSION.subs) do pcall(function() s:remove() end) end end
NXSESSION = { subs = {}, last = nil, before = {}, hold = 0, timer = nil, paused = false }
local S = NXSESSION

local function enabled()
    local f = io.open(DIR .. "/on")
    if f then f:close() end
    return f ~= nil
end

function S.save()
    if S.paused or not enabled() then return end
    local out, before = {}, {}
    for _, w in ipairs(hl.get_windows() or {}) do
        local ws, m = w.workspace, w.monitor
        local class = (w.class or ""):gsub("%c", "")
        -- only desktops 1-10 are restored; special ones hold minimized windows and the scratchpad
        if w.mapped and class ~= "" and ws and m and not ws.special and ws.id >= 1 and ws.id <= 10 then
            local line = table.concat({ class, ws.id, math.floor(w.at.x - m.x), math.floor(w.at.y - m.y),
                math.floor(w.size.x), math.floor(w.size.y), w.floating and 1 or 0, w.fullscreen == 1 and 1 or 0 }, "\t")
            -- full screen is a desktop for as long as it lasts, and as large as the screen: what counts is the place from before
            if (w.fullscreen or 0) >= 2 then line = S.before[w.address] or line end
            before[w.address] = line
            out[#out + 1] = line
        end
    end
    S.before = before
    table.sort(out)
    local text = table.concat(out, "\n") .. "\n"
    if text == S.last then return end
    local f = io.open(DIR .. "/windows.new", "w")
    if not f then return end
    local ok = f:write(text)
    if not (f:close() and ok) then os.remove(DIR .. "/windows.new"); return end -- full disk: the old list stays
    if os.rename(DIR .. "/windows.new", DIR .. "/windows") then S.last = text end
end

-- Saves QUIET seconds after a change, never while a closed window may be part of shutting down.
local arm
function arm(seconds)
    S.timer = hl.timer(function()
        S.timer = nil
        local left = S.hold - os.time()
        if left > 0 then arm(left) else pcall(S.save) end
    end, { timeout = seconds * 1000, type = "oneshot" })
end
local function soon(wait)
    if wait then S.hold = os.time() + wait end
    if not S.timer then arm(QUIET) end
end

function S.resume() S.paused = false; S.last = nil; soon() end

for _, e in ipairs({ "window.open", "window.active", "window.move_to_workspace", "window.fullscreen" }) do
    S.subs[#S.subs + 1] = hl.on(e, function() if not S.paused then soon() end end)
end
S.subs[#S.subs + 1] = hl.on("window.close", function() if not S.paused then soon(AFTER_CLOSE) end end)

S.subs[#S.subs + 1] = hl.on("hyprland.start", function()
    if not enabled() then return end
    S.paused = true -- the old list stays until its windows are back
    hl.exec_cmd("$HOME/.local/bin/nexus-late-start 12 $HOME/.local/bin/nexus-session restore")
    hl.timer(function() if S.paused then S.resume() end end, { timeout = 240000, type = "oneshot" })
end)
