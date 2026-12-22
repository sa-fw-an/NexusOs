-- NexusOS: macOS-style Mission Control (Quickshell config ~/.config/quickshell/mission).
-- Loaded from the end of custom/keybinds.lua so it can override the shell defaults.
-- 3/4 fingers up/down follow the fingers; SUPER+Tab toggles it; ALT+Tab is the window switcher.
-- the workspace-grid overview moves to SUPER+SHIFT+Tab.
local mission = dofile(os.getenv("HOME") .. "/.config/quickshell/mission/hypr.lua")
mission.setup({
    fingers = { 4 },
    unset_gestures = { { 4, "up" }, { 4, "down" } },
    unbind = { "SUPER + Tab", "ALT + Tab" },
    keys = { "SUPER + Tab" },
})
mission.switcher()
hl.bind("SUPER + SHIFT + Tab", hl.dsp.global("quickshell:overviewWorkspacesToggle"), { description = "Workspace grid overview" })
