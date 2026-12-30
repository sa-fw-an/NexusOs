-- No closing animation while every screen is off. For it Hyprland takes a picture of the closing window or panel, and
-- keeps the picture's memory until a screen draws again: 4 to 8 MB each time, for as long as the lid is closed.
-- "close" comes just before the picture is taken, so the screens are looked at right there and the rules last for that
-- one moment only.
local rules = {
    hl.window_rule({ name = "nexus-dark-close", match = { class = ".*" }, no_anim = true }),
    hl.layer_rule({ name = "nexus-dark-close-panels", match = { namespace = ".*" }, no_anim = true }),
}
local on = true
local function set(want)
    if on == want then return end
    on = want
    for _, r in ipairs(rules) do r:set_enabled(want) end
end
set(false)

local function dark()
    local any = false
    for _, m in ipairs(hl.get_monitors() or {}) do
        if m.dpms_status ~= false then return false end
        any = true
    end
    return any
end

local function closing()
    local ok, off = pcall(dark)
    set(ok and off)
    if on then hl.timer(function() set(false) end, { timeout = 1, type = "oneshot" }) end
end
-- the timer ends it; should that ever fail, the next window or panel to open or close does
local function opening() set(false) end

hl.on("window.close", closing)
hl.on("layer.closed", closing)
hl.on("window.open_early", opening)
hl.on("layer.opened", opening)
