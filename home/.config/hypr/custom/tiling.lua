-- Two ways to arrange windows, switched with SUPER+Y or in Settings > Multitasking:
--   floating  windows lie where you put them, with a title bar (minimise, maximise, close)
--   tiling    windows share the screen without overlapping and without a title bar
-- Tiles come in four styles (SUPER+SHIFT+Y goes to the next one):
--   auto    every new window splits the space of the focused one            (Hyprland dwindle, set up like Omarchy)
--   main    one large window, the others beside it                          (Hyprland master)
--   scroll  columns on a strip that slides sideways; none is ever squeezed  (Hyprland scrolling, after niri and PaperWM)
--   one     every window fills the screen, one at a time                    (Hyprland monocle)
-- Dialogs, pickers, picture-in-picture, Settings and windows kept on all desktops always float.
-- The choice is one line in ~/.local/state/nexus/window-layout ("tiling scroll"), which Settings reads.
-- Loaded from custom/rules.lua, which hands over the rule that floats every window.
NXTILE = NXTILE or { waiting = {} }
NXTILE.sized = NXTILE.sized or {}   -- windows with a floating size of their own to go back to
local FILE = (os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")) .. "/nexus/window-layout"
local ALWAYS_FLOAT = { "org.quickshell", "nexus-pick-image", "org.gnome.NautilusPreviewer", "org.gnome.Calculator", "org.pulseaudio.pavucontrol",
    "pavucontrol", "nm-connection-editor", "hyprpolkitagent", "hyprland-share-picker", "hyprland-dialog", "gcr-prompter" }
local floats, names = {}, {}
for i, c in ipairs(ALWAYS_FLOAT) do floats[c] = true; names[i] = c:gsub("%.", "\\.") end
local STYLES = { "auto", "main", "scroll", "one" }
local LAYOUT = { auto = "dwindle", main = "master", scroll = "scrolling", one = "monocle" }
local TEXT = { auto = { "Automatic", "auto_awesome_mosaic" }, main = { "Main and side", "splitscreen_right" },
    scroll = { "Scrolling columns", "view_column" }, one = { "One at a time", "crop_square" } }
-- the third preset of niri (a half) opens first; SUPER+Z walks through all of them
hl.config({ scrolling = { column_width = 0.5, explicit_column_widths = "0.333, 0.5, 0.667, 1.0", focus_fit_method = 1, follow_focus = 1,
    fullscreen_on_one_column = true }, master = { mfact = 0.55, new_status = "slave", smart_resizing = true } })

local function has(w, t)
    for _, x in ipairs(type(w.tags) == "table" and w.tags or {}) do if x == t or x == t .. "*" then return true end end
    return false
end
local function tag(a, t) hl.dispatch(hl.dsp.window.tag({ tag = t, window = "address:" .. a })) end
local function later(ms, fn) hl.timer(function() pcall(fn) end, { timeout = ms, type = "oneshot" }) end

-- a window that belongs into the tiles
function NXTILE.fits(w)
    local c, t = w.class or "", w.title or ""
    if floats[c] or c:match("^xdg%-desktop%-portal") or c:match("^polkit") or c:match("^pinentry") then return false end
    if w.pinned or has(w, "nx-modal") then return false end
    return not (t:match("^[Pp]icture[%- ]?[Ii]n[%- ]?[Pp]icture") or t:match("is sharing a window") or t:match("is sharing your screen")
        or t:match("^Open File") or t:match("^Select a File") or t:match("^Open Folder") or t:match("^Save As") or t:match("^File Upload"))
end

-- nx-tile: put into the tiles here. A tile has no title bar; nx-nobar tells Mission Control and the screenshots the same,
-- nx-bare that it is ours to take away again (apps with their own header have it anyway).
local function mark(w, on)
    if on and not has(w, "nx-tile") then
        tag(w.address, "+nx-tile")
        if not has(w, "nx-nobar") then tag(w.address, "+nx-nobar"); tag(w.address, "+nx-bare") end
    elseif not on and has(w, "nx-tile") then
        tag(w.address, "-nx-tile")
        if has(w, "nx-bare") then tag(w.address, "-nx-bare"); tag(w.address, "-nx-nobar") end
    end
end

-- one window into the current arrangement
function NXTILE.apply(a)
    local w = hl.get_window("address:" .. a)
    if not w or not w.mapped then return end
    if (w.fullscreen or 0) ~= 0 then NXTILE.waiting[a] = true; return end    -- when it leaves full screen
    NXTILE.waiting[a] = nil
    if NXTILE.on and NXTILE.fits(w) then
        mark(w, true)
        if w.floating then NXTILE.sized[a] = true; NXWM.float_tile(w) end
    elseif not NXTILE.on and not w.floating and has(w, "nx-tile") then
        mark(w, false)
        NXWM.float_tile(w)
        NXTILE.roomy(a)
    elseif not NXTILE.on then mark(w, false) end
end

-- SUPER+ALT+Space: only the active window, into the tiles or out of them
function NXTILE.one()
    local w = hl.get_active_window()
    NXWM.float_tile()
    w = w and hl.get_window("address:" .. w.address)
    if not w then return end
    local out = has(w, "nx-tile") and w.floating
    mark(w, NXTILE.on and not w.floating and NXTILE.fits(w))
    if out then NXTILE.roomy(w.address) end
end

-- opened as a tile, it never had a size of its own: a comfortable one instead of that of the tile, each a step further
function NXTILE.roomy(a)
    local w = hl.get_window("address:" .. a)
    local m = w and w.monitor
    if not m or not w.floating or NXTILE.sized[a] then return end
    NXTILE.sized[a] = true
    local s = (m.scale and m.scale > 0) and m.scale or 1
    local mw, mh = m.width / s, m.height / s
    if (m.transform or 0) % 2 == 1 then mw, mh = mh, mw end     -- a rotated screen
    local ww, wh = math.floor(mw * 0.62), math.floor(mh * 0.68)
    hl.dispatch(hl.dsp.window.resize({ x = ww, y = wh, window = "address:" .. a }))
    NXTILE.step = ((NXTILE.step or -1) + 1) % 5
    local by = (NXTILE.step - 2) * 36
    hl.dispatch(hl.dsp.window.move({ x = math.floor(m.x + (mw - ww) / 2 + by), y = math.floor(m.y + (mh - wh) / 2 + 24 + by), window = "address:" .. a }))
end

function NXTILE.save()
    os.execute("mkdir -p '" .. FILE:match("^(.*)/"):gsub("'", "'\\''") .. "'")
    local f = io.open(FILE .. ".new", "w")
    if not f then return end
    local ok = f:write(NXTILE.on and "tiling " or "floating ", NXTILE.style, "\n")
    if f:close() and ok then os.rename(FILE .. ".new", FILE) else os.remove(FILE .. ".new") end -- a full disk: the old file stays
end

-- the layout, and a frame that shows the focused tile: without title bars nothing else would
function NXTILE.rule()
    if NXTILE.float_rule then NXTILE.float_rule:set_enabled(not NXTILE.on) end
    hl.config({ general = { layout = NXTILE.on and LAYOUT[NXTILE.style] or "dwindle" } })
    NXTILE.colour()
end

-- in the accent colour of the theme, which hyprland/colors.lua (written at every change of colours) has for pinned windows
function NXTILE.colour()
    local f = io.open(os.getenv("HOME") .. "/.config/hypr/hyprland/colors.lua", "r")
    local c = f and (f:read("a") or ""):match('border_color%s*=%s*"rgba%((%x%x%x%x%x%x)')
    if f then f:close() end
    NXTILE.frames = NXTILE.frames or {}
    for k, r in pairs(NXTILE.frames) do if k ~= c or not NXTILE.on then r:set_enabled(false) end end
    if not NXTILE.on or not c then return end
    NXTILE.frames[c] = NXTILE.frames[c] or hl.window_rule({ name = "nexus-tile-frame-" .. c, match = { tag = "nx-tile" },
        border_size = 2, border_color = "rgba(" .. c .. "ff) rgba(" .. c .. "26)" })
    NXTILE.frames[c]:set_enabled(true)
end

local function say(title, text, icon)
    local function q(v) return "'" .. v:gsub("'", "'\\''") .. "'" end
    hl.dispatch(hl.dsp.exec_cmd("qs -c nexus ipc call island post " .. q(title) .. " " .. q(text) .. " " .. q(icon)))
end

function NXTILE.pick(style)      -- one of STYLES; turns tiling on
    if not LAYOUT[style] then return end
    local new = NXTILE.style ~= style
    NXTILE.style = style
    if not NXTILE.on then return NXTILE.set(true) end
    if not new then return end
    NXTILE.rule()
    NXTILE.save()
    say("Tiling", TEXT[style][1], TEXT[style][2])
end
function NXTILE.next()
    if not NXTILE.on then return NXTILE.set(true) end
    for i, v in ipairs(STYLES) do if v == NXTILE.style then return NXTILE.pick(STYLES[i % #STYLES + 1]) end end
end

function NXTILE.set(on, quiet)
    on = on and true or false
    if NXTILE.on == on then return end
    NXTILE.on = on
    NXTILE.rule()
    NXTILE.save()
    local front = hl.get_active_window()
    for _, w in ipairs(hl.get_windows() or {}) do
        if w.mapped and on and NXTILE.fits(w) then     -- a maximised window would hide the tiles, also one that waits behind another
            if NXMAX and NXMAX.want then NXMAX.want[w.address] = nil end
            if w.fullscreen == 1 then hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = "address:" .. w.address })) end
        end
        NXTILE.apply(w.address)
    end
    if front then     -- it stays in front: windows that begin to float are put on top one after the other
        hl.dispatch(hl.dsp.focus({ window = "address:" .. front.address }))
        hl.dispatch(hl.dsp.window.alter_zorder({ mode = "top", window = "address:" .. front.address }))
    end
    if quiet then return end
    if on then say("Tiling", TEXT[NXTILE.style][1], TEXT[NXTILE.style][2]) else say("Floating windows", "They lie where you put them", "select_window") end
end
function NXTILE.toggle() NXTILE.set(not NXTILE.on) end

-- SUPER+arrows and SUPER+Z on a tile (custom/snap.lua asks first); true = done here
local DIR = { left = "l", right = "r", up = "u", down = "d" }
function NXTILE.key(k)
    local w = hl.get_active_window()
    if not NXTILE.on or not w or w.floating or (w.fullscreen or 0) ~= 0 then return false end
    if DIR[k] then
        if NXTILE.style == "one" then hl.dispatch(hl.dsp.layout((k == "left" or k == "up") and "cycleprev" or "cyclenext"))
        else hl.dispatch(hl.dsp.focus({ direction = DIR[k] })) end
    elseif k == "pick" then
        local msg = ({ auto = "togglesplit", main = "swapwithmaster", scroll = "colresize +conf" })[NXTILE.style]
        if msg then hl.dispatch(hl.dsp.layout(msg)) end
    else return false end
    return true
end

-- SUPER+; and SUPER+': the share of a tile. Every style has its own word for it, and Hyprland shows an error for a wrong one
function NXTILE.share(sign)
    local w = hl.get_active_window()
    if not w or w.floating or (w.fullscreen or 0) ~= 0 then return end
    local msg = ({ auto = "splitratio %s0.1", main = "mfact %s0.05", scroll = "colresize %s0.05" })[NXTILE.on and NXTILE.style or "auto"]
    if msg then hl.dispatch(hl.dsp.layout(msg:format(sign))) end
end

if NXTILE.on == nil then
    local f = io.open(FILE, "r")
    local mode, style = ((f and f:read("l")) or ""):match("^(%a+) ?(%a*)$")
    if f then f:close() end
    NXTILE.on, NXTILE.style = mode == "tiling", LAYOUT[style or ""] and style or "auto"
end
NXTILE.rule()

if not NXTILE.loaded then
    NXTILE.loaded = true
    if hl.plugin and hl.plugin.hyprbars then
        hl.window_rule({ name = "nexus-nobar-tile", match = { tag = "nx-tile" }, ["hyprbars:no_bar"] = true })
    end
    -- from their first frame; the rule for all windows is off while windows tile
    hl.window_rule({ name = "nexus-float-always", match = { class = "^(" .. table.concat(names, "|") .. "|xdg-desktop-portal.*|polkit.*|pinentry.*)$" }, float = true })
    hl.on("window.open", function(w)
        if not w or not NXTILE.on then return end
        if not w.floating and not NXTILE.fits(w) then     -- known only by its title, or a dialog
            local to = "address:" .. w.address
            hl.dispatch(hl.dsp.window.float({ action = "enable", window = to }))
            hl.dispatch(hl.dsp.window.center({ window = to }))
            return
        end
        if not w.floating and NXTILE.fits(w) then mark(w, true) end
    end)
    hl.on("window.fullscreen", function(w)
        if w and NXTILE.waiting[w.address] and (w.fullscreen or 0) == 0 then
            local a = w.address
            later(80, function() NXTILE.apply(a) end)        -- after custom/fullscreen.lua brought it back to its desktop
        end
    end)
    local bar = NEXUS_BAR_APPLY       -- runs at every change of colours
    if bar then NEXUS_BAR_APPLY = function(...) bar(...); if NXTILE.on then pcall(NXTILE.colour) end end end
    hl.on("window.close", function(w) if w then NXTILE.waiting[w.address], NXTILE.sized[w.address] = nil, nil end end)
end
