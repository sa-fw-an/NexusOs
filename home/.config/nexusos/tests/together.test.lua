-- lua together.test.lua [custom folder] : dialogs that go along with their window and get its keys, and tiles that keep their places over
-- full screen (hypr/custom: wm, minimize, carry, fullscreen, arrange; quickshell/mission/hypr.lua). The Hyprland here does what the real one
-- (0.57) does in three things: a window with an open modal dialog gets no keys, a window that is moved away hands them on, tiles are split.
local DIR = arg[1] or os.getenv("HOME") .. "/.config/hypr/custom"
local bad, n = 0, 0
local function eq(what, got, want) n = n + 1; if got ~= want then bad = bad + 1; print("FAIL " .. what .. ": " .. tostring(got) .. ", not " .. tostring(want)) end end
local run_dir = os.tmpname(); os.remove(run_dir); os.execute("mkdir -p " .. run_dir)
local getenv = os.getenv
os.getenv = function(k) if k == "XDG_RUNTIME_DIR" then return run_dir end return getenv(k) end
package.path = DIR .. "/../?.lua;" .. package.path

local W
local GAP, AREA = 4, { x = 5, y = 45, w = 1910, h = 1030 }
local function find(s) for _, w in ipairs(W.wins) do if "address:" .. w.address == s then return w end end end
local function tell(ev, ...) for _, f in ipairs(W.on[ev] or {}) do f(...) end end
local function desk(id)
    if not W.desks[id] then W.desks[id] = { id = id, name = tostring(id), monitor = W.mon, tiled_layout = W.layout, nodes = {}, special = type(id) == "string" or nil } end
    if type(id) == "string" then W.desks[id].id = -98 end
    return W.desks[id]
end
-- dwindle, after DwindleAlgorithm.cpp (preserve_split on)
local function place(node, x, y, w, h)
    node.x, node.y, node.w, node.h = x, y, w, h
    if node.win then
        local l, t, r, b = x > AREA.x and GAP or 0, y > AREA.y and GAP or 0, x + w < AREA.x + AREA.w - 1 and GAP or 0, y + h < AREA.y + AREA.h - 1 and GAP or 0
        node.win.at, node.win.size = { x = math.floor(x + l + 0.5), y = math.floor(y + t + 0.5) }, { x = math.floor(w - l - r + 0.5), y = math.floor(h - t - b + 0.5) }
    elseif node.top then local f = h / 2 * node.ratio; place(node[1], x, y, w, f); place(node[2], x, y + f, w, h - f)
    else local f = w / 2 * node.ratio; place(node[1], x, y, f, h); place(node[2], x + f, y, w - f, h) end
end
local function full_on(d) for _, w in ipairs(W.wins) do if w.workspace == d and w.fullscreen ~= 0 then return w end end end
local function lay(d)
    if d.cols then for i, c in ipairs(d.cols) do c.w.layout = { name = "scrolling", column = { index = i - 1, width = c.width, windows = { c.w } } } end return end
    for _, w in ipairs(W.wins) do if w.workspace == d and w.fullscreen ~= 0 then return end end
    if d.layout_master then
        for i, w in ipairs(d.nodes) do
            local k = #d.nodes - 1
            w.at = i == 1 and { x = 5, y = 45 } or { x = 1060, y = 45 + math.floor(1030 / k) * (i - 2) }
            w.size = i == 1 and { x = k == 0 and 1910 or 1050, y = 1030 } or { x = 850, y = math.floor(1030 / k) - 8 }
        end
    elseif d.root then place(d.root, AREA.x, AREA.y, AREA.w, AREA.h) end
end
local function leaf(d, w)
    local hit
    local function go(node, up) if not node then return end if node.win == w then hit = { node, up } elseif not node.win then go(node[1], node); go(node[2], node) end end
    go(d.root); return hit and hit[1], hit and hit[2]
end
local function col(d, w) for i, c in ipairs(d.cols) do if c.w == w then return i, c end end end
local function untile(d, w)
    if d.cols then table.remove(d.cols, col(d, w)); w.layout = nil; return lay(d) end
    if d.layout_master then for i, x in ipairs(d.nodes) do if x == w then table.remove(d.nodes, i) end end return lay(d) end
    local node, up = leaf(d, w)
    if not node then return end
    if not up then d.root = nil return end
    local other = up[1] == node and up[2] or up[1]
    for k in pairs(up) do up[k] = nil end
    for k, v in pairs(other) do up[k] = v end
    lay(d)
end
local function tile(d, w)
    if W.layout == "scrolling" then      -- a new column after the focused one, else the last
        d.cols = d.cols or {}
        local i = W.active and W.active ~= w and W.active.workspace == d and not W.active.floating and col(d, W.active)
        table.insert(d.cols, (i or #d.cols) + 1, { w = w, width = 0.5 }); return lay(d)
    end
    if d.layout_master then
        local onto = W.active and W.active.workspace == d and W.active == d.nodes[1] and #d.nodes > 1
        table.insert(d.nodes, onto and 1 or #d.nodes + 1, w); return lay(d)
    end
    if not d.root then d.root = { win = w } return lay(d) end
    local on = W.active and W.active ~= w and W.active.workspace == d and leaf(d, W.active)
    if not on then             -- the tile next to the pointer
        local best
        for _, o in ipairs(W.wins) do
            local l = o ~= w and leaf(d, o)
            if l then
                local dx, dy = math.max(l.x - W.p.x, 0, W.p.x - l.x - l.w), math.max(l.y - W.p.y, 0, W.p.y - l.y - l.h)
                if not best or dx * dx + dy * dy < best then best, on = dx * dx + dy * dy, l end
            end
        end
    end
    local old, new, pre = { win = on.win }, { win = w }, d.pre
    d.pre = nil
    local wide, before = on.w > on.h, nil
    if pre then wide, before = pre == "l" or pre == "r", pre == "l" or pre == "u"
    elseif wide then before = W.p.x < on.x + on.w / 2 else before = W.p.y < on.y + on.h / 2 end
    on.win, on.top, on.ratio, on[1], on[2] = nil, not wide, 1, before and new or old, before and old or new
    lay(d)
end
local function hidden_by_dialog(w) if w.xwayland then return false end for _, o in ipairs(W.wins) do if o.parent == w and o.mapped then return true end end return false end
local function focus(w)
    if not w or W.locked or hidden_by_dialog(w) or W.active == w then return end
    local f = not w.floating and W.layout ~= "scrolling" and full_on(w.workspace)      -- on_focus_under_fullscreen = 2
    W.active = w
    if f and f ~= w then f.fullscreen = 0; lay(f.workspace); tell("window.fullscreen", f) end
    W.count = W.count - 1; w.focus_history_id = W.count
    if w.floating then w.over = true end
    tell("window.active", w, 4)
end
-- a column is as wide as the screen in full screen, and has its width again when that ends, also when it only changes desktops
local function set_full(w, v)
    local was, _, c = w.fullscreen, nil, nil
    if w.workspace.cols and not w.floating then _, c = col(w.workspace, w) end
    w.fullscreen = v
    if c and was == 0 and v ~= 0 then c.keep, c.width = c.width, v == 2 and 1.005 or 1 elseif c and v == 0 and c.keep then c.keep, c.width = nil, c.keep end
    lay(w.workspace); tell("window.fullscreen", w)
end
local function show(d) if W.mon.active_workspace ~= d then W.mon.active_workspace = d; local best; for _, w in ipairs(W.wins) do if w.workspace == d and (not best or w.focus_history_id < best.focus_history_id) then best = w end end; W.active = nil; focus(best) end end
local function move(o)
    local w = o.window and find(o.window) or W.active
    if o.x then if w.floating then w.at = { x = o.x, y = o.y } end return end
    if tostring(o.workspace):match("^r[+-]%d") then o.workspace = W.mon.active_workspace.id + tonumber(o.workspace:sub(2)) end
    local from, d = w.workspace, desk(type(o.workspace) == "string" and tonumber(o.workspace) or o.workspace)
    if from == d then return end
    local full = w.fullscreen; if full ~= 0 then set_full(w, 0) end
    if not w.floating then untile(from, w) end
    w.workspace = d; tell("window.move_to_workspace", w, d)
    if not w.floating then tile(d, w) end
    if full ~= 0 then set_full(w, full); for _, x in ipairs(W.wins) do if x.workspace == d and x ~= w then x.over = false end end end
    if o.follow == false then
        if W.active == w then W.active = nil; for _, x in ipairs(W.wins) do if x.workspace == from and not W.active then focus(x) end end end
    else W.mon.active_workspace = d; focus(w) end
end
local function start(layout)
    W = { wins = {}, on = {}, timers = {}, desks = {}, p = { x = 5, y = 5 }, count = 1000, layout = layout or "dwindle", sent = {} }
    W.mon = { name = "a", x = 0, y = 0, width = 1920, height = 1080, scale = 1, transform = 0, reserved = { top = 40 } }
    W.mon.active_workspace = desk(1)
    local none = function() return function() end end
    local win = { move = function(o) return function() move(o) end end, alter_zorder = function(o) return function() local w = find(o.window); w.over = o.mode == "top" end end,
        tag = none, pin = none, bring_to_top = none, close = none, fullscreen = none, center = none,
        float = function(o) return function() local w = find(o.window); local want = o.action == "enable"; if want == w.floating then return end
            if want then w.floating = true; untile(w.workspace, w) else w.floating = false; tile(w.workspace, w) end end end,
        swap = function(o) return function() local a, b, l = find(o.window), find(o.target), W.mon.active_workspace.nodes; for i, x in ipairs(l) do if x == a then l[i] = b elseif x == b then l[i] = a end end lay(W.mon.active_workspace) end end,
        resize = function(o) return function()
            local w = find(o.window)
            if w.floating then w.size = { x = o.x, y = o.y } return end
            local _, up = leaf(w.workspace, w)
            if not up or not o.relative then return end
            local by = up.top and o.y / up.h or not up.top and o.x / up.w or 0
            up.ratio = math.max(0.1, math.min(1.9, up.ratio + by * 2)); lay(w.workspace)
        end end }
    hl = setmetatable({ plugin = { load = none() }, version = function() return "0.57.2" end, dispatch = function(f) f() end,
        on = function(e, f) W.on[e] = W.on[e] or {}; table.insert(W.on[e], f) end,
        timer = function(f, o) local t = { f = f, on = true, again = o.type == "repeat" }; function t:set_enabled(v) self.on = v end; table.insert(W.timers, t); return t end,
        get_config = function(k) return k == "animations.enabled" end, config = none(), get_window = find, get_windows = function() return W.wins end, get_layers = function() return {} end,
        get_active_window = function() return W.active end, get_cursor_pos = function() return W.p end, get_monitors = function() return { W.mon } end, get_active_monitor = function() return W.mon end,
        get_active_workspace = function() return W.mon.active_workspace end, get_workspace = function(id) return W.desks[id] end, get_current_submap = function() return "" end, is_key_down = function() return false end,
        get_active_special_workspace = function() end, define_submap = function() end, bind = function(k, f) W.keys = W.keys or {}; W.keys[k] = f; return { set_enabled = function() end } end,
        get_workspaces = function() local l = {}; for id, d in pairs(W.desks) do local used = d == W.mon.active_workspace; for _, w in ipairs(W.wins) do used = used or w.workspace == d end; if used then l[#l + 1] = d end end return l end,
        get_workspace_windows = function(id) local l = {}; for _, w in ipairs(W.wins) do if w.workspace.id == id then l[#l + 1] = w end end return l end,
        dsp = setmetatable({ window = setmetatable(win, { __index = function() return none end }), workspace = { rename = none, toggle_special = none }, event = function(t) return function() W.sent[#W.sent + 1] = t end end,
            layout = function(m) return function()
                local d = W.mon.active_workspace; d.pre = m:match("^preselect (%a)")
                local i, c = nil, nil; if d.cols and W.active then i, c = col(d, W.active) end
                if c and m == "swapcol l" then table.remove(d.cols, i); table.insert(d.cols, i == 1 and #d.cols + 1 or i - 1, c) end
                if c and m:match("^colresize") then c.width = tonumber(m:match("^colresize ([%d.]+)$")) end
                lay(d)
            end end,
            focus = function(o) return function() if o.window then local w = find(o.window); if W.mon.active_workspace ~= w.workspace then show(w.workspace) end; focus(w) elseif o.workspace then
                local to = tostring(o.workspace); show(desk(to:match("^r[+-]") and W.mon.active_workspace.id + tonumber(to:sub(2)) or tonumber(to))) end end end }, { __index = function() return none end }) },
        { __index = function() return function() return { set_enabled = function() end } end end })
    for k in pairs(package.loaded) do if k:find("^custom") then package.loaded[k] = nil end end
    package.loaded["custom.still"], package.loaded["custom.wheel"] = function(f) return f() end, true
    NXWM, NXCARRY, NXMIN, NXTILE, NXSESSION, NXNAMES, NXDESK, MC_RULES = nil, nil, nil, nil, nil, nil, nil, nil
    dofile(DIR .. "/fullscreen.lua"); dofile(DIR .. "/wm.lua"); dofile(DIR .. "/minimize.lua"); dofile(DIR .. "/carry.lua")
end
local function win(a, t)
    t = t or {}
    local w = { address = a, mapped = true, floating = t.tiled ~= true, fullscreen = 0, class = t.class or "app", title = a, tags = t.parent and { "nx-modal*" } or {}, pid = t.pid or 7, parent = t.parent,
        at = { x = 100, y = 100 }, size = { x = 600, y = 400 }, monitor = W.mon, workspace = desk(t.desk or 1), focus_history_id = 999 }
    W.wins[#W.wins + 1] = w
    if t.tiled then tile(w.workspace, w) end
    focus(w); return w
end
local function run() for _ = 1, 12 do local l = W.timers; W.timers = {}; for _, t in ipairs(l) do if t.again then table.insert(W.timers, t) elseif t.on then t.f() end end end end
local function name() return W.active and W.active.address or "nobody" end
local function full(w, on) set_full(w, on and 2 or 0); run() end

-- dialogs
local function editor() local other = win("mail", { pid = 9 }); local e = win("editor"); return e, win("ask", { parent = e }), other end
do start(); local e, ask = editor()
    move({ workspace = 3, follow = false, window = "address:editor" }); eq("moved to another desktop: its dialog", ask.workspace.id, 3)
    move({ workspace = 1, follow = false, window = "address:editor" }); eq("and back", ask.workspace.id, 1) end
do start(); local e, ask, other = editor(); focus(other)
    e.fullscreen = 2; W.active = e; tell("window.fullscreen", e); run()
    eq("full screen: the dialog comes along", ask.workspace, e.workspace); eq("it is on a space of its own", e.workspace.id, 2)
    eq("it has the keys", name(), "ask"); eq("and lies above the window", ask.over, true)
    full(e, false); eq("out of full screen: the dialog", ask.workspace.id, 1); eq("the keys", name(), "ask") end
do start(); local a = win("one"); local b = win("two"); local ask = win("ask", { parent = b })
    move({ workspace = 3, follow = false, window = "address:one" }); eq("two windows of one app, one goes: the dialog stays", ask.workspace.id, 1) end
do start(); local e, ask = editor(); local pip = win("pip"); pip.pinned = true
    move({ workspace = 3, follow = false, window = "address:editor" }); eq("a picture-in-picture of the app does not hold the dialog", ask.workspace.id, 3) end
do start(); local e, ask, other = editor(); focus(other)
    NXMIN.minimize("editor"); run(); eq("minimised: the dialog, too", ask.workspace.name, "special:minimized"); eq("the keys go to the other app", name(), "mail")
    NXMIN.restore("editor"); run(); eq("restored: the dialog is back", ask.workspace.id, 1); eq("and has the keys", name(), "ask") end
do start(); local e, ask = editor(); local more = win("more", { parent = ask }); focus(find("address:mail"))
    NXMIN.minimize("editor"); run(); NXMIN.restore("editor"); run(); eq("a dialog of a dialog has the keys", name(), "more") end
do start(); local e, ask = editor()
    NXMIN.minimize(); run(); eq("minimise while the dialog has the keys: the window goes", e.workspace.name, "special:minimized"); eq("with the dialog", ask.workspace, e.workspace) end
do start(); local e, ask = editor()
    NXCARRY.send(4); eq("send while the dialog has the keys: the window goes", e.workspace.id, 4); eq("with the dialog", ask.workspace.id, 4) end
do start(); local e, ask = editor()
    NXCARRY.carry("4"); run(); eq("take along while the dialog has the keys: the window", e.workspace.id, 4); eq("the dialog", ask.workspace.id, 4); eq("the view", W.mon.active_workspace.id, 4); eq("the keys", name(), "ask") end
for key, to in pairs({ ["SUPER + SHIFT + Page_Up"] = 2, ["SUPER + SHIFT + Page_Down"] = 4 }) do
    W = nil; start(); W.keys = {}; NXCARRY = nil; dofile(DIR .. "/carry.lua")
    W.mon.active_workspace = desk(3); local e = win("editor", { desk = 3 }); local ask = win("ask", { parent = e, desk = 3 })
    W.keys[key](); run(); eq(key .. " on the dialog: the window", e.workspace.id, to); eq("the dialog", ask.workspace.id, to)
    eq("the view", W.mon.active_workspace.id, to); eq("the keys", name(), "ask")
end
-- the app has a second window on the same desktop: the dialog in front goes along all the same, the second window stays
local function pair() start(); local one = win("one"); local two = win("two"); return one, two, win("ask", { parent = two }) end
do local one, two, ask = pair()
    NXCARRY.carry("r+1"); run(); eq("two windows, taken along from the dialog: its window", two.workspace.id, 2); eq("the dialog", ask.workspace.id, 2)
    eq("the other window", one.workspace.id, 1); eq("the keys", name(), "ask") end
do local one, two, ask = pair()
    NXCARRY.send(4); eq("two windows, sent from the dialog: its window", two.workspace.id, 4); eq("the dialog", ask.workspace.id, 4); eq("the other window", one.workspace.id, 1) end
do local one, two, ask = pair()
    NXMIN.minimize(); run(); eq("two windows, minimised from the dialog: its window", two.workspace.name, "special:minimized"); eq("the dialog", ask.workspace, two.workspace); eq("the other window", one.workspace.id, 1)
    NXMIN.restore("two"); run(); eq("both back: the dialog", ask.workspace.id, 1); eq("the keys", name(), "ask")
    focus(one); move({ workspace = 3, follow = false, window = "address:one" }); eq("later the other window goes alone", ask.workspace.id, 1) end
do start(); local e = win("editor"); local ask = win("ask", { parent = e })
    NXMIN.minimize("ask"); run(); eq("minimise the dialog by its address: the window", e.workspace.name, "special:minimized"); eq("the dialog", ask.workspace, e.workspace)
    NXMIN.restore("editor"); run(); eq("both back: the window", e.workspace.id, 1); eq("the dialog", ask.workspace.id, 1); eq("the keys", name(), "ask") end
do start(); local e = win("editor"); local ask = win("ask", { parent = e }); local a = win("mail", { pid = 9 })
    dofile(DIR .. "/../../quickshell/mission/hypr.lua").switcher()
    W.keys["ALT + Tab"](); MC_SWITCH.at("editor"); MC_SWITCH.commit()
    eq("Alt+Tab to a window with a dialog", name(), "ask")
    local trying = 0; for _, t in ipairs(W.timers) do if t.again and t.on then trying = trying + 1 end end
    eq("Alt+Tab is done then", trying, 0) end

do start(); local a = win("a"); local ask = win("b", { parent = a }); local c = win("c", { pid = 9 })
    dofile(DIR .. "/gestures.lua"); local met = {}
    for _ = 1, 4 do NXG.window(1); met[#met + 1] = name() end
    eq("swipe to the next window, past one with a dialog", table.concat(met, " "), "b c b c") end

-- tiles: every tile of every arrangement goes full screen and comes back, with the pointer in every corner
local function build(plan) -- { window, on which, side, ratio }
    start()
    for _, p in ipairs(plan) do
        if p[2] then focus(find("address:" .. p[2])); desk(1).pre = p[3] end
        local w = win(p[1], { tiled = true, class = p[1], pid = #W.wins + 20 })
        if p[4] then local _, up = leaf(desk(1), w); up.ratio = p[4]; lay(desk(1)) end
    end
end
local function picture() local l = {}; for _, w in ipairs(W.wins) do l[#l + 1] = ("%s %d,%d %dx%d"):format(w.address, w.at.x, w.at.y, w.size.x, w.size.y) end table.sort(l); return table.concat(l, " | ") end
local function near(p, q) local a, b = {}, {}; for v in p:gmatch("%d+") do a[#a + 1] = tonumber(v) end for v in q:gmatch("%d+") do b[#b + 1] = tonumber(v) end
    if #a ~= #b then return false end for i = 1, #a do if math.abs(a[i] - b[i]) > 2 then return false end end return p:gsub("%d", "") == q:gsub("%d", "") or true end
for what, plan in pairs({
    ["two side by side"] = { { "A" }, { "B", "A", "r" } }, ["two, a third and two thirds"] = { { "A" }, { "B", "A", "r", 0.66 } }, ["one above the other"] = { { "A" }, { "B", "A", "d", 1.3 } },
    ["one left, two right"] = { { "A" }, { "B", "A", "r", 0.8 }, { "C", "B", "d", 1.4 } }, ["two left, one right"] = { { "A" }, { "B", "A", "r" }, { "C", "A", "d", 0.7 } },
    ["four in a grid"] = { { "A" }, { "B", "A", "r", 1.2 }, { "C", "A", "d", 0.8 }, { "D", "B", "d", 1.3 } },
    ["a spiral of five"] = { { "A" }, { "B", "A", "r" }, { "C", "B", "d", 0.8 }, { "D", "C", "r" }, { "E", "D", "d", 1.5 } } }) do
    for i = 1, #plan do for _, p in ipairs({ { 5, 5 }, { 1900, 1000 }, { 960, 50 } }) do
        build(plan); W.p = { x = p[1], y = p[2] }
        local was, w = picture(), W.wins[i]
        focus(w); full(w, true); local away = w.workspace.id; full(w, false)
        eq(what .. ", " .. w.address .. " has a space of its own", away, 2)
        eq(what .. ", " .. w.address .. " back" .. (near(was, picture()) and "" or ("\n   " .. was .. "\n   " .. picture() .. "\n")), near(was, picture()), true)
        eq(what .. ", " .. w.address .. " has the keys", name(), w.address)
    end end
end
do build({ { "A" }, { "B", "A", "r", 0.7 }, { "C", "B", "d" } }); local was = picture()
    local a, b = find("address:A"), find("address:B")
    focus(a); full(a, true); show(desk(1)); focus(b); full(b, true); full(b, false); show(a.workspace); full(a, false)
    eq("two full screen at once, back in turn", near(was, picture()), true) end
do build({ { "A" }, { "B", "A", "r" }, { "C", "B", "d" } }); local a = find("address:A")
    focus(a); full(a, true); show(desk(1)); local d = win("D", { tiled = true, class = "D", pid = 90 }); show(a.workspace); full(a, false)
    eq("another tile opened meanwhile: it comes back all the same", a.workspace.id, 1); eq("tiled", a.floating, false) end
for i = 1, 4 do
    start("master"); desk(1).layout_master = true
    for _, a in ipairs({ "A", "B", "C", "D" }) do win(a, { tiled = true, class = a, pid = #W.wins + 20 }) end
    local was, w = picture(), W.wins[i]
    focus(w); full(w, true); full(w, false); eq("main and side, number " .. i, picture(), was)
end
-- several away at once, back in every order
local function perms(l) if #l < 2 then return { l } end local out = {}
    for i = 1, #l do local rest = { table.unpack(l) }; local x = table.remove(rest, i); for _, p in ipairs(perms(rest)) do out[#out + 1] = { x, table.unpack(p) } end end return out end
for what, plan in pairs({
    ["a spiral"] = { { "A" }, { "B", "A", "r" }, { "C", "B", "d", 0.8 }, { "D", "C", "r", 1.2 } }, ["a grid of columns"] = { { "A" }, { "B", "A", "r" }, { "C", "A", "d" }, { "D", "B", "d" } },
    ["a grid of rows"] = { { "A" }, { "B", "A", "d" }, { "C", "A", "r" }, { "D", "B", "r" } }, ["four abreast"] = { { "A" }, { "B", "A", "r" }, { "C", "A", "r" }, { "D", "B", "r" } },
    ["one and a stack"] = { { "A" }, { "B", "A", "r", 0.7 }, { "C", "B", "d" }, { "D", "B", "d", 1.3 } } }) do
    local wrong, last, runs = 0, "", 0
    for _, out in ipairs(perms({ "A", "B", "C", "D" })) do for away = 2, 3 do for _, back in ipairs(perms({ table.unpack(out, 1, away) })) do
        if away == 2 and out[3] < out[4] or away == 3 then
            build(plan); W.p = { x = 960, y = 1070 }; local was = picture(); runs = runs + 1
            for i = 1, away do NXMIN.minimize(out[i]); run() end
            for _, a in ipairs(back) do NXMIN.restore(a); run() end
            if not near(was, picture()) then wrong = wrong + 1; last = table.concat(out, "", 1, away) .. " away, " .. table.concat(back) .. " back: " .. picture() .. " was " .. was end
        end
    end end end
    eq(what .. ": several in the Dock, wrong of " .. runs .. " " .. last, wrong, 0)
end
do build({ { "A" }, { "B", "A", "r", 0.7 }, { "C", "B", "d" }, { "D", "C", "r" } }); local was, b, c = picture(), find("address:B"), find("address:C")
    focus(b); full(b, true); show(desk(1)); NXMIN.minimize("C"); run(); show(b.workspace); focus(b); full(b, false); NXMIN.restore("C"); run()
    eq("one full screen, one in the Dock", near(was, picture()), true) end
do build({ { "A" }, { "B", "A", "r" }, { "C", "B", "d" }, { "D", "C", "r" } }); NXMIN.minimize("B"); run(); NXMIN.minimize("C"); run()
    win("N", { tiled = true, pid = 90 }); NXMIN.restore("B"); run(); NXMIN.restore("C"); run()
    local all = 0; for _, w in ipairs(W.wins) do if w.workspace.id == 1 and not w.floating then all = all + 1 end end
    eq("another tile opened meanwhile: all are tiles there", all, 5) end
do local wrong, last = 0, ""
    for _, p in ipairs(perms({ 1, 2, 3, 4 })) do for _, back in ipairs({ { p[1], p[2] }, { p[2], p[1] } }) do
        start("master"); desk(1).layout_master = true
        for _, a in ipairs({ "A", "B", "C", "D" }) do win(a, { tiled = true, class = a, pid = #W.wins + 20 }) end
        local was = picture()
        for i = 1, 2 do NXMIN.minimize(W.wins[p[i]].address); run() end
        for _, i in ipairs(back) do NXMIN.restore(W.wins[i].address); run() end
        if picture() ~= was then wrong = wrong + 1; last = p[1] .. p[2] .. " away, " .. table.concat(back) .. " back: " .. picture() end
    end end
    eq("main and side: two in the Dock, wrong of 48 " .. last, wrong, 0) end

-- columns
local function columns(...)
    start("scrolling")
    for i, width in ipairs({ ... }) do win(("ABCDE"):sub(i, i), { tiled = true, pid = 20 + i }); desk(1).cols[i].width = width end
    lay(desk(1))
end
local function cols(id) local l = {}; for _, c in ipairs(desk(id or 1).cols or {}) do l[#l + 1] = ("%s %.3f"):format(c.w.address, c.width) end return table.concat(l, " ") end
for _, plan in ipairs({ { 0.5 , 0.5 }, { 0.333, 0.667, 0.5 }, { 1, 0.4, 0.45, 0.8 } }) do for i = 1, #plan do
    columns(table.unpack(plan)); local was, w = cols(), W.wins[i]
    focus(w); full(w, true); eq("column " .. i .. " has a space of its own", w.workspace.id, 2); full(w, false)
    eq("column " .. i .. " of " .. #plan .. " after full screen", cols(), was); eq("with the keys", name(), w.address)
    columns(table.unpack(plan)); w = W.wins[i]; focus(w); NXMIN.minimize(); run(); eq("minimised", w.workspace.name, "special:minimized")
    focus(W.wins[i % #plan + 1]); NXMIN.restore(w.address); run()
    eq("column " .. i .. " of " .. #plan .. " after minimising", cols(), was); eq("with the keys", name(), w.address)
end end
do columns(0.4, 0.6, 0.7); local was, w = cols(), W.wins[2]; focus(w); set_full(w, 1); run(); eq("maximised", cols(), "A 0.400 B 1.000 C 0.700")
    NXMIN.minimize(); run(); NXMIN.restore("B"); run(); eq("minimised while maximised: back in its place, still maximised", cols(), "A 0.400 B 1.000 C 0.700") end
do columns(0.4, 0.6, 0.7); local b, c = W.wins[2], W.wins[3]; NXMIN.minimize("B"); run(); NXMIN.minimize("C"); run(); NXMIN.restore("B"); run(); NXMIN.restore("C"); run()
    eq("two minimised, back in turn", cols(), "A 0.400 B 0.600 C 0.700") end
do columns(0.4, 0.6, 0.7); local b = W.wins[2]; focus(b); full(b, true); show(desk(1)); focus(W.wins[1]); win("N", { tiled = true, pid = 90 }); show(b.workspace); full(b, false)
    eq("a column opened meanwhile", cols(), "A 0.400 B 0.600 N 0.500 C 0.700") end
do columns(0.4); local a = W.wins[1]; NXMIN.minimize("A"); run(); NXMIN.restore("A"); run(); eq("the only column, minimised", cols(), "A 0.400") end
do columns(0.4, 0.6); NXMIN.minimize("B"); run(); show(desk(5)); NXMIN.restore("B"); run(); eq("minimised, back on another desktop", cols(5), "B 0.600") end

-- tiles, minimised and back
for i = 1, 3 do for _, p in ipairs({ { 5, 5 }, { 960, 1070 } }) do
    build({ { "A" }, { "B", "A", "r", 0.8 }, { "C", "B", "d", 1.4 } }); W.p = { x = p[1], y = p[2] }
    local was, w = picture(), W.wins[i]; focus(w); NXMIN.minimize(); run(); NXMIN.restore(w.address); run()
    eq("tile " .. i .. " minimised and back", near(was, picture()), true); eq("with the keys", name(), w.address)
end end

-- an app opened while another is in full screen: a tile ends that, and is where the user is afterwards
local function open(a, t) t.desk = W.mon.active_workspace.id; local w = win(a, t); tell("window.open", w); run(); return w end
for _, style in ipairs({ "dwindle", "master" }) do
    local function two() start(style); if style == "master" then for i = 1, 3 do desk(i).layout_master = true end end
        win("A", { tiled = true, pid = 21 }); return win("B", { tiled = true, pid = 22 }) end
    local b = two(); full(b, true); eq(style .. ": a space of its own", b.workspace.id, 2)
    local c = open("C", { tiled = true, pid = 23 })
    eq(style .. ": opened over full screen, the old one is home", b.workspace.id, 1); eq("the new one is in view", c.workspace, W.mon.active_workspace); eq("on the desktop", c.workspace.id, 1); eq("with the keys", name(), "C")
    b = two(); full(b, true); local d = win("D", { tiled = true, pid = 24, desk = 1 }); tell("window.open", d); show(b.workspace); focus(b); full(b, false)
    eq(style .. ": opened on the desktop meanwhile: the old one has the keys", name(), "B")
end
do start(); win("A", { tiled = true, pid = 21 }); local b = win("B", { tiled = true, pid = 22 }); full(b, true); local old = win("old", { tiled = true, pid = 25, desk = 7 })
    show(b.workspace); W.active = b; move({ workspace = 2, follow = false, window = "address:old" }); full(b, false)
    eq("a window the user had put beside it stays there", old.workspace.id, 2) end
do start(); win("A", { pid = 21 }); local b = win("B", { pid = 22 }); full(b, true); local c = open("C", { pid = 23 })
    eq("floating: full screen stays", b.fullscreen, 2); eq("the new one is over it", c.workspace.id, 2); eq("with the keys", name(), "C") end
do start(); win("A", { tiled = true, pid = 21 }); local b = win("B", { tiled = true, pid = 22 }); full(b, true)
    local c = win("C", { tiled = true, pid = 23, desk = 2 }); tell("window.open", c); set_full(c, 2); run()
    eq("opened in full screen over another: in view", c.workspace, W.mon.active_workspace); eq("in full screen", c.fullscreen, 2); eq("with the keys", name(), "C"); eq("the old one is home", b.workspace.id, 1) end

-- the dialog's own address, from a list or the Dock
do start(); local e, ask = editor(); NXMIN.minimize("editor"); run(); NXMIN.restore("ask"); run()
    eq("restored by the dialog: the window", e.workspace.id, 1); eq("the dialog", ask.workspace.id, 1); eq("the keys", name(), "ask") end
do start(); local e, ask = editor(); NXMIN.minimize("editor"); NXMIN.restore("ask"); run()
    eq("restored by the dialog before it had left: the window", e.workspace.id, 1); eq("the dialog", ask.workspace.id, 1) end

-- a dialog closes. Hyprland: window.close first; then, if the closed one had the keys, the window of that desktop that had them last.
-- `late`: the app takes the "modal" back only a moment after the dialog is gone.
local function close(w, late)
    if not late then w.parent = nil end
    local had = W.active == w
    tell("window.close", w)
    w.mapped = false
    for i, x in ipairs(W.wins) do if x == w then table.remove(W.wins, i) end end
    if late then w.mapped = true; table.insert(W.wins, w); w.workspace = desk(99) end      -- only what blocks its parent
    if had then
        if W.active == w then W.active = nil end
        local best; for _, x in ipairs(W.wins) do if x ~= w and x.workspace == w.workspace or late and x ~= w and x.workspace == W.mon.active_workspace then
            if not best or x.focus_history_id < best.focus_history_id then best = x end end end
        focus(best)
    end
    if late then w.mapped, w.parent = false, nil; for i, x in ipairs(W.wins) do if x == w then table.remove(W.wins, i) end end end
end
local function met() local l = {}; W.on["window.active"] = W.on["window.active"] or {}; table.insert(W.on["window.active"], function(w) l[#l + 1] = w and w.address end); return l end
local function tick(n) for _ = 1, n do for _, t in ipairs({ table.unpack(W.timers) }) do if t.again and t.on then t.f() end end end end
local function used() start(); local b = win("B"); local ask = win("ask", { parent = b }); local z = win("Z", { pid = 9 }); focus(ask); return b, ask, z end
do local b, ask, z = used(); local l = met(); close(ask); eq("the dialog closes: its window has the keys", name(), "B"); eq("and nobody else for a moment", table.concat(l, " "), "B"); eq("it is on top", b.over, true); run(); eq("later, too", name(), "B") end
do local b, ask, z = used(); close(ask, true); eq("the app is slow to take the modal back: at first", name(), "Z"); tick(1); eq("then", name(), "B"); eq("on top", b.over, true); focus(z); tick(20); eq("and that was all", name(), "Z") end
do start(); local b = win("B"); local ask = win("ask", { parent = b }); close(ask, true); eq("slow and alone: at first", name(), "nobody"); tick(2); eq("slow and alone: then", name(), "B") end
do local b, ask, z = used(); local other = win("other", { parent = b }); focus(ask); close(ask); tick(30); eq("its window has another dialog open: that waits", name() ~= "B", true); other.parent = nil; tick(30); eq("tried for a moment only", name() ~= "B", true) end
do local b, ask, z = used(); local hold = win("hold", { parent = b, pid = 7 }); focus(ask); close(ask); tick(1); local y = win("Y", { pid = 11 }); hold.parent = nil; tick(9); eq("slow, and the user is in another window by then", name(), "Y") end
do local b, ask, z = used(); focus(z); close(ask); run(); eq("a dialog without the keys closes", name(), "Z") end
do local b, ask, z = used(); move({ workspace = 3, follow = false, window = "address:B" }); move({ workspace = 1, follow = false, window = "address:ask" }); W.active = nil; focus(ask); close(ask); run()
    eq("its window is on another desktop", name(), "Z"); eq("the view stays", W.mon.active_workspace.id, 1) end
do local b, ask, z = used(); b.workspace = desk("special:minimized"); close(ask); run(); eq("its window is in the Dock", name(), "Z"); eq("and stays there", b.workspace.name, "special:minimized") end
do local b, ask, z = used(); NXMIN.minimize("B"); local l = met(); close(ask); eq("its window is on the way into the Dock", table.concat(l, " "), "Z"); run(); eq("and arrives", b.workspace.name, "special:minimized"); eq("the keys", name(), "Z") end
do local b, ask, z = used(); close(ask); close(b); run(); eq("the app quits, dialog first", name(), "Z") end
do local b, ask, z = used(); close(b); close(ask); run(); eq("the app quits, window first", name(), "Z") end
do local b, ask, z = used(); W.locked = true; W.active = nil; close(ask); run(); eq("locked: nobody", name(), "nobody") end
do local b, ask, z = used(); W.locked = true; close(ask); run(); eq("locked with the dialog as the last one", name(), "nobody") end
do start(); local b = win("B"); local ask = win("ask", { parent = b }); local more = win("more", { parent = ask }); local z = win("Z", { pid = 9 }); focus(more)
    close(more); run(); eq("a dialog of a dialog closes: the dialog has the keys", name(), "ask"); focus(z); focus(ask); close(ask); run(); eq("then the window", name(), "B") end
do local one, two, ask = pair(); focus(one); local z = win("Z", { pid = 9 }); focus(ask); close(ask); run(); eq("two windows, the other one used later: the keys go to its own", name(), "two") end
do local one, two, ask = pair(); focus(one); focus(ask); NXCARRY.send(4); eq("and it is its own that is sent", two.workspace.id, 4); eq("not the other", one.workspace.id, 1); eq("with the dialog", ask.workspace.id, 4) end
do start(); local z = win("Z", { pid = 9 }); local b = win("B"); local tool = win("tool"); focus(z); focus(tool); close(tool); run(); eq("a window that is no dialog: as Hyprland has it", name(), "Z") end

os.execute("rm -r " .. run_dir)
print(bad == 0 and ("all %d passed"):format(n) or ("%d of %d failed"):format(bad, n)); os.exit(bad == 0)
