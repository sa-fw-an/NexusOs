-- macOS-style Mission Control (Quickshell config ~/.config/quickshell/mission).
-- Loaded from the end of custom/keybinds.lua so it can override the shell defaults.
-- 4 fingers up/down follow the fingers; SUPER+Tab and SUPER+SHIFT+Tab toggle it; ALT+Tab is the window switcher.
local mission = dofile(os.getenv("HOME") .. "/.config/quickshell/mission/hypr.lua")
mission.setup({
    fingers = { 4 },
    keys = { "SUPER + Tab" },
})
mission.switcher()
hl.bind("SUPER + SHIFT + Tab", function() hl.dispatch(hl.dsp.event("mc:toggle")) end, { description = "Mission Control" })
