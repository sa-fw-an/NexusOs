-- remembers which apps are open, for "Reopen windows after a restart" (Settings > Multitasking).
-- Off by default: nothing is written while ~/.local/state/nexus/session/on is missing. No background program:
-- a list is written a moment after windows change, and ~/.local/bin/nexus-session opens it once at the next start.
-- Only app class, desktop, place and size are kept: no titles, no commands.
-- Design after hypr-session-restore by VX1D (event-driven save after a quiet moment, saving paused while
-- restoring, crash-loop guard) and by UpayanChatterjee (silent placement, late windows matched by class), both MIT.
local DIR = os.getenv("HOME") .. "/.local/state/nexus/session"
local EVERY = 15 -- seconds: a window that is only dragged or resized tells nobody
local QUIET, AFTER_CLOSE = 3, 20 -- seconds. Shutting down closes every window: the session ends before 20 s are over.

if NXSESSION and NXSESSION.subs then for _, s in ipairs(NXSESSION.subs) do pcall(function() s:remove() end) end end
for _, t in ipairs({ "tick", "timer", "late" }) do if NXSESSION and NXSESSION[t] then pcall(function() NXSESSION[t]:set_enabled(false) end) end end
-- before: address -> desktop and box a window had when it was last neither maximised nor full screen
-- quiet: address -> true for a window whose full screen must not take the view along (custom/fullscreen.lua)
NXSESSION = { subs = {}, last = nil, before = NXSESSION and NXSESSION.before or {}, hold = 0, timer = nil, tick = nil, paused = false, quiet = {} }
local S = NXSESSION

-- There once the windows of this session are back (nexus-session writes it). Loading a plugin makes Hyprland read its
-- config again in the middle of the start: what a variable said is gone then, a file is not.
local BACK = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/nexus-session-back." .. (os.getenv("HYPRLAND_INSTANCE_SIGNATURE") or "0")

local function exists(path) local f = io.open(path); if f then f:close() end return f ~= nil end
local function enabled()
    local f = io.open(DIR .. "/on")
    if f then f:close() end
    return f ~= nil
end

function S.save()
    if S.paused or not enabled() then return end
    local out = {}
    local front = hl.get_active_window()
    front = front and front.address
    for _, w in ipairs(hl.get_windows() or {}) do
        local ws, m = w.workspace, w.monitor
        local class = (w.class or ""):gsub("%c", "")
        local mini = ws and ws.name == "special:minimized"
        if w.mapped and class ~= "" and ws and m and (mini or not ws.special and ws.id >= 1) then
            local mode = w.fullscreen or 0
            if mode == 0 and not mini and NXMAX and NXMAX.want[w.address] then mode = 1 end -- maximised, behind another one (keepmax.lua)
            local full = mode & 2 ~= 0
            local box = (mini or mode ~= 0) and S.before[w.address]
                or { mini and 1 or ws.id, math.floor(w.at.x - m.x), math.floor(w.at.y - m.y), math.floor(w.size.x), math.floor(w.size.y) }
            S.before[w.address] = box
            -- full screen is a desktop of its own for as long as it lasts: what counts is the one it came from
            local desk = full and (NXSPACES_ORIGIN and NXSPACES_ORIGIN(w.address) or box[1]) or mini and box[1] or ws.id
            -- 0 a window, 1 maximised, 2 full screen, 3 full screen and in front, 4 minimised
            local how = mini and 4 or full and (w.address == front and 3 or 2) or mode ~= 0 and 1 or 0
            if desk <= 10 then     -- only these are restored; the space of a full-screen app may have a higher number
                out[#out + 1] = table.concat({ class, desk, box[2], box[3], box[4], box[5], w.floating and 1 or 0, how }, "\t")
            end
        end
    end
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
local function held() -- seconds; the clock may have been set back meanwhile
    local left = S.hold - os.time()
    return left <= AFTER_CLOSE and left or 0
end
function arm(seconds)
    S.timer = hl.timer(function()
        S.timer = nil
        local left = held()
        if left > 0 then arm(left) else pcall(S.save) end
    end, { timeout = seconds * 1000, type = "oneshot" })
end
local function soon(wait)
    if wait then S.hold = os.time() + wait end
    if not S.timer then arm(QUIET) end
end

S.tick = hl.timer(function()
    if not S.timer and held() <= 0 then pcall(S.save) end
end, { timeout = EVERY * 1000, type = "repeat" })

-- a window that opens has its own size for a moment, even if it goes to full screen at once
S.subs[#S.subs + 1] = hl.on("window.open", function(w)
    local a = w and w.address
    hl.timer(function()
        local o = a and hl.get_window("address:" .. a)
        local ws, m = o and o.workspace, o and o.monitor
        if not S.before[a] and ws and m and not ws.special and ws.id > 0 and (o.fullscreen or 0) == 0 then
            S.before[a] = { ws.id, math.floor(o.at.x - m.x), math.floor(o.at.y - m.y), math.floor(o.size.x), math.floor(o.size.y) }
        end
    end, { timeout = 150, type = "oneshot" })
end)

function S.resume()
    S.paused = false; S.last = nil; soon()
    -- the last window may still be growing to full screen (custom/fullscreen.lua waits for that, longer with slow animations)
    local quiet = S.quiet
    hl.timer(function() for a in pairs(quiet) do quiet[a] = nil end end, { timeout = 3000, type = "oneshot" })
end

-- desktops got other numbers (map: old -> new): a minimised window goes back to the same one
function S.renumber(map) for _, b in pairs(S.before) do b[1] = map[b[1]] or b[1] end end

for _, e in ipairs({ "window.open", "window.active", "window.move_to_workspace", "window.fullscreen" }) do
    S.subs[#S.subs + 1] = hl.on(e, function() if not S.paused then soon() end end)
end
S.subs[#S.subs + 1] = hl.on("window.close", function(w)
    if w then S.before[w.address], S.quiet[w.address] = nil, nil end
    if not S.paused then soon(AFTER_CLOSE) end
end)

S.subs[#S.subs + 1] = hl.on("hyprland.start", function()
    if not enabled() then return end
    hl.exec_cmd("$HOME/.local/bin/nexus-late-start 12 $HOME/.local/bin/nexus-session restore")
end)

if enabled() and not exists(BACK) then
    S.paused = true -- the old list stays until its windows are back
    S.late = hl.timer(function() if S.paused then S.resume() end end, { timeout = 240000, type = "oneshot" })
end
