-- lua dark-close.test.lua [path of darkclose.lua]
local file = arg[1] or (os.getenv("HOME") .. "/.config/hypr/custom/darkclose.lua")
local screens, on, timers, rules, broken = {}, {}, {}, {}, false
local function rule(r)
    assert(r.no_anim == true and r.name, "rule without name or no_anim")
    r.enabled = true
    function r:set_enabled(v) self.enabled = v end
    rules[#rules + 1] = r
    return r
end
hl = {
    window_rule = rule, layer_rule = rule,
    get_monitors = function() if broken then error("no list") end return screens end,
    on = function(name, fn) on[name] = fn end,
    timer = function(fn) timers[#timers + 1] = fn end,
}
dofile(file)
local bad = 0
local function is(want, what)
    local ok = #rules == 2
    for _, r in ipairs(rules) do ok = ok and r.enabled == want end
    if not ok then bad = bad + 1 end
    print((ok and "ok   " or "FAIL ") .. what)
end
local function tick() local t = timers; timers = {}; for _, fn in ipairs(t) do fn() end end
local ON, OFF = { dpms_status = true }, { dpms_status = false }

is(false, "after loading: animations as usual")
for _, ev in ipairs({ "window.close", "layer.closed" }) do
    screens = { ON }; on[ev](); is(false, ev .. ", screen on: as usual")
    screens = { OFF, ON }; on[ev](); is(false, ev .. ", one of two screens on: as usual")
    screens = {}; on[ev](); is(false, ev .. ", no screen: as usual")
    screens = { OFF }; on[ev](); is(true, ev .. ", screen off: no picture")
    on[ev](); is(true, ev .. ", a second one at once: no picture")
    tick(); is(false, ev .. ": as usual a moment later")
    screens = { OFF, OFF }; on[ev](); is(true, ev .. ", both screens off: no picture"); timers = {}
    screens = { ON }; on[ev](); is(false, ev .. ", timer lost, screen on again: as usual")
end
for _, ev in ipairs({ "window.open_early", "layer.opened" }) do
    screens = { OFF }; on["window.close"](); timers = {}
    on[ev](); is(false, ev .. ", timer lost: as usual")
end
screens = { OFF }; on["window.close"](); timers = {}
broken = true; on["window.close"](); is(false, "screens cannot be read: as usual")
os.exit(bad == 0 and 0 or 1)
