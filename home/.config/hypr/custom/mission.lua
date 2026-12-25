-- macOS-style Mission Control (Quickshell config ~/.config/quickshell/mission).
-- Loaded from the end of custom/keybinds.lua so it can override the shell defaults.
-- SUPER+Tab and SUPER+SHIFT+Tab toggle it; ALT+Tab is the window switcher; the touchpad gestures are in custom/gestures.lua.
local mission = dofile(os.getenv("HOME") .. "/.config/quickshell/mission/hypr.lua")
local gestures = pcall(require, "custom.gestures") and NXG and NXG.apply
mission.setup({
    fingers = gestures and {} or { 4 },
    keys = { "SUPER + Tab" },
})
mission.switcher()
hl.bind("SUPER + SHIFT + Tab", function() hl.dispatch(hl.dsp.event("mc:toggle")) end, { description = "Mission Control" })

if gestures then pcall(NXG.apply, NXG.DEFAULTS) end -- settings-ui.lua applies the user's own after this
