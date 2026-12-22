-- luacheck config for the NexusOS Hyprland Lua config (~/.config/hypr); used by nexus-lint.
-- Style: the luacheck defaults (https://luacheck.readthedocs.io/en/stable/config.html) with the
-- host API declared, as Neovim/AwesomeWM configs do. Anything not listed here must be `local`.
std = "lua54"
codes = true
max_line_length = false
read_globals = { "hl" }  -- Hyprland's Lua API, provided by the compositor
globals = {
    -- set in hyprland/lib/init.lua and hyprland/variables.lua, read across files
    "HOME", "is_file_exists", "create_if_not_exists", "workspace_in_group", "workspaceGroupSize",
    "terminal", "browser", "fileManager", "codeEditor", "textEditor", "officeSoftware",
    "taskManager", "volumeMixer", "settingsApp",
    -- NexusOS shared state (custom/*.lua)
    "NX", "NXD", "NEXUS_BAR", "NEXUS_BAR_APPLY",
    "NEXUS_STYLE", "NEXUS_STYLE_RULES", -- custom/theme.lua (apply-style.sh)
}
-- settings-ui-lib wraps hl.bind/unbind/gesture/define_submap to record shortcuts for Settings.
files["custom/settings-ui-lib.lua"] = { globals = { "hl" } }
