-- A tile that comes back from its own full-screen space or the Dock takes its old place. Hyprland adds a tile that comes from
-- another desktop where the pointer happens to be, or at the end.  Used by custom/fullscreen.lua and custom/minimize.lua.
--   local r = M.out(w, go)  go() moves w away; r: the tiles around it before, and how they closed the gap
--   M.back(w, r, desk)      moves w there again; false: they are arranged another way by now, nothing was done
local M = {}
local NEAR = 4      -- px: gaps and rounding

local function run(d) return hl.dispatch(d) end
local function sel(a) return "address:" .. a end
local function layout(msg) run(hl.dsp.layout(msg)) end
local function focus(a)
    run(hl.dsp.focus({ window = sel(a) }))
    local w = hl.get_active_window()
    return w ~= nil and w.address == a
end
local function box(w) return { a = w.address, x = w.at.x, y = w.at.y, r = w.at.x + w.size.x, b = w.at.y + w.size.y } end
local function boxes(desk, but)      -- of the tiles there; nil while one of them covers the others
    local out = {}
    for _, o in ipairs(hl.get_workspace_windows(desk) or {}) do
        if o.address ~= but and o.mapped then
            if (o.fullscreen or 0) ~= 0 then return nil end
            if not o.floating and not o.hidden then out[#out + 1] = box(o) end
        end
    end
    return out
end
local function same(p, q) return math.abs(p.x - q.x) < NEAR and math.abs(p.y - q.y) < NEAR and math.abs(p.r - q.r) < NEAR and math.abs(p.b - q.b) < NEAR end
local function by_name(l) local t = {}; for _, p in ipairs(l) do t[p.a] = p end return t end
local function column(w)
    local c = not w.floating and type(w.layout) == "table" and w.layout.column
    return type(c) == "table" and c.index and c or nil
end
local function around(l)
    local t = { x = math.huge, y = math.huge, r = -math.huge, b = -math.huge }
    for _, p in ipairs(l) do t.x, t.y, t.r, t.b = math.min(t.x, p.x), math.min(t.y, p.y), math.max(t.r, p.r), math.max(t.b, p.b) end
    return t
end

-- the columns there from left to right, with those that left before (in the Dock, in full screen) still in between
local orders = {}
local function columns(desk)
    local cols = {}
    for _, o in ipairs(hl.get_workspace_windows(desk) or {}) do
        local c = o.mapped and column(o)
        if c then cols[#cols + 1] = { a = o.address, i = c.index } end
    end
    table.sort(cols, function(p, q) return p.i < q.i end)
    return cols
end
local function in_order(desk, cols)
    local out, at = {}, {}
    for i, c in ipairs(cols) do out[i], at[c.a] = c.a, i end
    local last = 0
    for _, a in ipairs(orders[desk] or {}) do
        if at[a] then for i, v in ipairs(out) do if v == a then last = i end end
        elseif hl.get_window(sel(a)) then last = last + 1; table.insert(out, last, a) end
    end
    orders[desk] = out
    return out
end

-- main and side: the main one, then the others from top to bottom
local function slots(l)
    table.sort(l, function(p, q) if math.abs(p.x - q.x) >= NEAR then return p.x < q.x end return p.y < q.y end)
    return l
end

local function before(w)
    local ws = w.workspace
    if w.floating or not ws then return nil end
    local r = { layout = ws.tiled_layout, old = boxes(ws.id, w.address) }
    local col = column(w)
    if col then
        r.old, r.alone = r.old or {}, #(col.windows or {}) == 1
        r.width = (w.fullscreen or 0) == 0 and col.width or nil
        r.order = in_order(ws.id, columns(ws.id))
        return r
    end
    if not r.old or #r.old == 0 then return nil end
    r.own = (w.fullscreen or 0) == 0 and box(w) or nil
    if r.layout == "master" and r.own then r.order = in_order(ws.id, slots(boxes(ws.id))) end
    return r
end

local going      -- { address, r }
function M.out(w, go)
    local r, desk = before(w), w.workspace and w.workspace.id
    going = r and { w.address, r }
    local ok, err = pcall(go)
    going = nil
    if not ok then error(err, 0) end
    if r then
        r.now = boxes(desk)
        if r.layout == "dwindle" and r.now then M.away(w.address, r) end
    end
    return r
end
-- A column in full screen is as wide as the screen. The move ends full screen for a moment, still on the old desktop, and the
-- column has its own width again.
hl.on("window.fullscreen", function(w)
    if not going or not w or w.address ~= going[1] or (w.fullscreen or 0) ~= 0 then return end
    local col = column(w)
    if col then going[2].width = col.width end
end)

-- the splits these boxes were made with: { a } is one tile, { first, second, side by side } two parts; nil: no such splits
local function tree(l)
    if #l == 1 then return l[1] end
    for _, k in ipairs({ { "x", "r" }, { "y", "b" } }) do
        table.sort(l, function(p, q) return p[k[1]] < q[k[1]] end)
        local far = -math.huge
        for i = 1, #l - 1 do
            far = math.max(far, l[i][k[2]])
            if l[i + 1][k[1]] >= far - NEAR then
                local one, two = tree({ table.unpack(l, 1, i) }), tree({ table.unpack(l, i + 1) })
                return one and two and { one, two, wide = k[1] == "x" } or nil
            end
        end
    end
end
-- all of them: a grid can have been cut into columns or into rows first
local function trees(l)
    if #l == 1 then return { l[1] } end
    local out = {}
    for _, k in ipairs({ { "x", "r" }, { "y", "b" } }) do
        table.sort(l, function(p, q) return p[k[1]] < q[k[1]] end)
        local s, far = { table.unpack(l) }, -math.huge
        for i = 1, #s - 1 do
            far = math.max(far, s[i][k[2]])
            if s[i + 1][k[1]] >= far - NEAR then
                for _, one in ipairs(trees({ table.unpack(s, 1, i) })) do
                    for _, two in ipairs(trees({ table.unpack(s, i + 1) })) do
                        if #out < 300 then out[#out + 1] = { one, two, wide = k[1] == "x" } end
                    end
                end
            end
        end
    end
    return out
end
local function leaves(t, out)
    out = out or {}
    if t.a then out[#out + 1] = t else leaves(t[1], out); leaves(t[2], out) end
    return out
end
-- c is the room of t, c.gap the space between two tiles. weigh: which share of its room the first part of every split has
local function part(t, c, mid)
    if t.wide then return { x = c.x, y = c.y, r = mid, b = c.b }, { x = mid, y = c.y, r = c.r, b = c.b } end
    return { x = c.x, y = c.y, r = c.r, b = mid }, { x = c.x, y = mid, r = c.r, b = c.b }
end
local function weigh(t, c)
    if t.a then return end
    local p, q = around(leaves(t[1])), around(leaves(t[2]))
    local mid = t.wide and (p.r + q.x) / 2 or (p.b + q.y) / 2
    t.share = t.wide and (mid - c.x) / (c.r - c.x) or (mid - c.y) / (c.b - c.y)
    local one, two = part(t, c, mid)
    weigh(t[1], one); weigh(t[2], two)
end
-- t without those that are away, with the places the tiles have then: the other half of a split takes the whole room
local function without(t, gone, c, all, gap)
    if t.a then
        if gone[t.a] then return nil end
        local function inset(v, edge) return math.abs(v - edge) < 1 and 0 or gap / 2 end
        return { a = t.a, x = c.x + inset(c.x, all.x), y = c.y + inset(c.y, all.y), r = c.r - inset(c.r, all.r), b = c.b - inset(c.b, all.b) }
    end
    local one, two = part(t, c, t.wide and c.x + (c.r - c.x) * t.share or c.y + (c.b - c.y) * t.share)
    local function left(p) for _, l in ipairs(leaves(p)) do if not gone[l.a] then return true end end return false end
    if not left(t[1]) then return without(t[2], gone, c, all, gap) end
    if not left(t[2]) then return without(t[1], gone, c, all, gap) end
    return { without(t[1], gone, one, all, gap), without(t[2], gone, two, all, gap), wide = t.wide }
end
local function alike(p, q)      -- the same tiles in the same places
    if not p or not q or #p ~= #q then return false end
    local t = by_name(q)
    for _, v in ipairs(p) do if not t[v.a] or not same(v, t[v.a]) then return false end end
    return true
end

-- The tiles of a desktop with those that are away still in it, so several can come back in any order:
-- { trees = how it can have been cut, gone = { address = true }, last = the places when we last saw it, all, gap }
local wholes = {}
local function sift(s, now)     -- keeps the cuts that lead to what is there now
    local ok = {}
    for _, t in ipairs(s.trees) do
        local rest = without(t, s.gone, s.all, s.all, s.gap)
        if rest and alike(leaves(rest), now) then ok[#ok + 1] = t end
    end
    s.trees, s.last = ok, now
    if #ok > 0 and next(s.gone) then return s end
    for i, v in ipairs(wholes) do if v == s then table.remove(wholes, i) break end end
end
local function other_half(r)    -- the tiles that closed the gap, and on which side of them it was
    local old, now, grown, big = by_name(r.old), by_name(r.now), {}, {}
    for _, p in ipairs(r.now) do if old[p.a] and not same(p, old[p.a]) then grown[#grown + 1] = old[p.a]; big[#big + 1] = now[p.a] end end
    if #grown == 0 then return nil end
    local s, l = around(grown), around(big)
    if s.x - l.x > NEAR then return grown, true, true, s, l
    elseif l.r - s.r > NEAR then return grown, true, false, s, l
    elseif s.y - l.y > NEAR then return grown, false, true, s, l
    elseif l.b - s.b > NEAR then return grown, false, false, s, l end
end
function M.away(a, r)
    for _, s in ipairs(wholes) do
        local rest, had = {}, false
        for _, p in ipairs(s.last) do if p.a == a then had = true else rest[#rest + 1] = p end end
        if had and alike(rest, r.old) then
            s.gone[a] = true
            r.whole = sift(s, r.now)
            if r.whole then return end
            break
        end
    end
    if #r.old > 7 then return end      -- the ways to cut a row grow threefold with each tile: the screen would stand still
    local own, gap = r.own, 8
    if not own then       -- it was in full screen: its place is what the others took
        local _, wide, first_part, s, l = other_half(r)
        if not s then return end
        own = { a = a, x = s.x, y = s.y, r = s.r, b = s.b }
        if wide and first_part then own.x, own.r = l.x, s.x - gap elseif wide then own.x, own.r = s.r + gap, l.r
        elseif first_part then own.y, own.b = l.y, s.y - gap else own.y, own.b = s.b + gap, l.b end
    end
    local list = { own, table.unpack(r.old) }
    local s = { trees = trees(list), gone = { [a] = true }, all = around(list) }
    for _, p in ipairs(list) do for _, q in ipairs(list) do      -- the space between two neighbours
        if p.y < q.b and q.y < p.b and q.x > p.r and q.x - p.r < 60 then gap = math.min(s.gap or 60, q.x - p.r); s.gap = gap end
        if p.x < q.r and q.x < p.r and q.y > p.b and q.y - p.b < 60 then gap = math.min(s.gap or 60, q.y - p.b); s.gap = gap end
    end end
    s.gap = gap
    for _, t in ipairs(s.trees) do weigh(t, s.all) end
    wholes[#wholes + 1] = s
    r.whole = sift(s, r.now)
end

local function first(t) while not t.a do t = t[1] end return t end
local function divide(a, wide, by)      -- the line between a tile and its neighbour, so many px to the right or down
    if math.abs(by) >= 1 then run(hl.dsp.window.resize({ x = wide and by or 0, y = wide and 0 or by, relative = true, window = sel(a) })) end
end
-- the first tile of t fills the room of all of them: the others join it again, the outer splits first
local function split(t)
    if t.a then return end
    local one, two = first(t[1]), first(t[2])
    focus(one.a)
    layout("preselect " .. (t.wide and "r" or "d"))
    run(hl.dsp.window.float({ action = "disable", window = sel(two.a) }))
    local w = hl.get_window(sel(two.a))
    if w then divide(two.a, t.wide, t.wide and two.x - w.at.x or not t.wide and two.y - w.at.y or 0) end
    split(t[1]); split(t[2])
end

local function to(w, desk) run(hl.dsp.window.move({ workspace = desk, follow = false, window = sel(w.address) })) end

-- w beside the tiles of t, which have been one half of a split with it (wide: side by side; before: w is the first)
local function join(w, t, wide, before, desk)
    local s, one = around(leaves(t)), first(t).a
    if not focus(one) then return false end
    for _, p in ipairs(leaves(t)) do if p.a ~= one then run(hl.dsp.window.float({ action = "enable", window = sel(p.a) })) end end
    focus(one)
    layout("preselect " .. (wide and (before and "l" or "r") or (before and "u" or "d")))
    to(w, desk)
    local o = hl.get_window(sel(one))
    if o then
        local c = box(o)
        divide(w.address, wide, wide and (before and s.x - c.x or s.r - c.r) or not wide and (before and s.y - c.y or s.b - c.b) or 0)
    end
    split(t)
    return true
end

local function dwindle(w, r, desk)
    local grown, wide, before = other_half(r)
    local t = grown and tree(grown)
    return t and join(w, t, wide, before, desk) or false
end

local function into_whole(w, s, desk)
    local function find(t)      -- the split with w in it
        if not t or t.a then return end
        for i = 1, 2 do if t[i].a == w.address then return t[3 - i], t.wide, i == 1 end end
        local n, wide, before = find(t[1])
        if n then return n, wide, before end
        return find(t[2])
    end
    s.gone[w.address] = nil
    local t, wide, before = find(without(s.trees[1], s.gone, s.all, s.all, s.gap))
    if not t or not join(w, t, wide, before, desk) then s.gone[w.address] = true return false end
    sift(s, boxes(desk) or {})
    return true
end

local function master(w, r, desk)      -- the same places as before, only not everyone in his own
    to(w, desk)
    local holds, old = boxes(desk) or {}, by_name(r.old)
    if #holds ~= #r.old + 1 then return true end
    for i = 1, #holds do
        for j = 1, #holds do
            local p, q = holds[i], holds[j]
            if i ~= j and old[q.a] and same(p, old[q.a]) and p.a ~= q.a then
                run(hl.dsp.window.swap({ window = sel(q.a), target = sel(p.a) }))
                p.a, q.a = q.a, p.a
                break
            end
        end
    end
    return true
end

local function master_order(w, r, desk)      -- others are away, too: the order counts
    to(w, desk)
    local holds, here, want = slots(boxes(desk) or {}), {}, {}
    for _, p in ipairs(holds) do here[p.a] = true end
    for _, a in ipairs(r.order) do if here[a] then want[#want + 1] = a end end
    if #want ~= #holds then return true end
    for i, p in ipairs(holds) do
        for j = i + 1, #holds do
            if holds[j].a == want[i] and p.a ~= want[i] then
                run(hl.dsp.window.swap({ window = sel(p.a), target = sel(want[i]) }))
                p.a, holds[j].a = holds[j].a, p.a
            end
        end
    end
    return true
end

local function scrolling(w, r, desk)      -- beside the nearest one that is there; else where Hyprland puts it, as wide as it was
    if not r.alone then return false end
    local there = {}
    for _, o in ipairs(hl.get_workspace_windows(desk) or {}) do if o.mapped and column(o) then there[o.address] = true end end
    local me = 0
    for i, a in ipairs(r.order) do if a == w.address then me = i end end
    local left, right = false, false
    for i = me - 1, 1, -1 do left = left or there[r.order[i]] and focus(r.order[i]) end
    if not left then for i = me + 1, #r.order do right = right or there[r.order[i]] and focus(r.order[i]) end end
    to(w, desk)                          -- a new column opens after the focused one
    if not focus(w.address) then return true end
    if right then layout("swapcol l") end
    if r.width and (w.fullscreen or 0) == 0 then layout(("colresize %.4f"):format(r.width)) end
    return true
end

-- The desktop has to be in view: Hyprland sends layout messages there.
function M.back(w, r, desk)
    local ws = hl.get_active_workspace()
    if not r or not ws or ws.id ~= desk or ws.tiled_layout ~= r.layout then return false end
    if r.layout == "scrolling" then return scrolling(w, r, desk) end
    if not r.now then return false end
    local is, now = boxes(desk), by_name(r.now)
    local s = r.whole
    if s and s.gone[w.address] and #s.trees > 0 and alike(is, s.last) then return into_whole(w, s, desk) end
    if r.layout == "master" and is and r.order and not alike(is, r.now) then return master_order(w, r, desk) end
    if not is or #is ~= #r.now or #is ~= #r.old then return false end
    for _, p in ipairs(is) do if not now[p.a] or not same(p, now[p.a]) then return false end end
    if r.layout == "dwindle" then return dwindle(w, r, desk) end
    if r.layout == "master" then return master(w, r, desk) end
    return false
end

return M
