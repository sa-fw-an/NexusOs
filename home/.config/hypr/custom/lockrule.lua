-- What a key may do while the screen is locked: volume, brightness, play and pause, the keyboard layout, the lid, the
-- lights of Caps Lock and Num Lock. Nothing else, whatever a bind says: a stranger at a locked computer must not start
-- a recording or a screenshot, or put the computer to sleep. One rule for every bind of every file: Hyprland only
-- runs binds with the `locked` flag on a locked screen, and this takes the flag away from all others.
-- They go on working while the screen is open. Loaded before every file that binds keys (custom/env.lua).
-- By what the key does, not by its name, so it still holds when Settings moves a shortcut to another key.
local ALLOWED = {
    global = { "^quickshell:brightnessIncrease$", "^quickshell:brightnessDecrease$", "^quickshell:lockKeysChanged$" },
    exec_cmd = { -- whole commands: nothing may stand before or after
        "^wpctl set%-volume @DEFAULT_A?U?D?I?O?_?SINK@ [%d.]+%%?[+-]?[ %-l%d.]*$",
        "^wpctl set%-mute @DEFAULT_A?U?D?I?O?_?SINK@ [%w]+$",
        "^wpctl set%-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set%-volume @DEFAULT_AUDIO_SINK@ 2%%%+ %-l 1%.5$",
        "^bash ~/%.config/quickshell/nexus/scripts/media/volume%.sh up 2 1%.5$",
        "^bash ~/%.config/quickshell/nexus/scripts/media/volume%.sh down 2$",
        "^playerctl play%-pause$",
        "^bash ~/%.config/quickshell/nexus/scripts/media/key%.sh play%-pause$",
        "^hyprctl switchxkblayout [%w:%-]+ [%w]+$",
    },
}
NXLOCKRULE = { refused = {} } -- keys that asked for more (for the test)

local fine = setmetatable({}, { __mode = "k" })
for kind, patterns in pairs(ALLOWED) do
    local make = hl.dsp[kind]
    hl.dsp[kind] = function(what, ...)
        local d = make(what, ...)
        if d ~= nil and type(what) == "string" then
            for _, p in ipairs(patterns) do if what:match(p) then fine[d] = true end end
        end
        return d
    end
end

local bind = hl.bind
hl.bind = function(key, dsp, opts)
    if type(opts) == "table" and opts.locked and not fine[dsp] and not tostring(key):match("^switch:") then
        local o = {}
        for k, v in pairs(opts) do if k ~= "locked" then o[k] = v end end
        NXLOCKRULE.refused[#NXLOCKRULE.refused + 1] = tostring(key)
        opts = o
    end
    return bind(key, dsp, opts)
end
