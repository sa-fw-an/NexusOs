-- This file sources other files in `hyprland` and `custom` folders
-- Your own additions belong in the files in `custom`

-- A file with an error must not take the ones after it away: without the keys nobody can open a terminal to repair it.
-- Hyprland is told about all errors at the end and shows them.
local errors = {}
local function try(load, what)
    local ok, err = pcall(load, what)
    if not ok then errors[#errors + 1] = tostring(err) end
end

-- Internal stuff --
require("hyprland.lib")
try(require, "hyprland.services")
local function own(path, load, what) -- a file that need not be there
    if is_file_exists(HOME .. path) then try(load, what) end
end

-- Environment variables --
try(require, "hyprland.env")
own("/.config/hypr/custom/env.lua", require, "custom.env")

-- Default configurations --
try(require, "hyprland.execs")
try(require, "hyprland.general")
try(require, "hyprland.rules")
try(require, "hyprland.colors")
try(require, "hyprland.keybinds")

-- Custom configurations --
own("/.config/hypr/custom/execs.lua", require, "custom.execs")
own("/.config/hypr/custom/general.lua", require, "custom.general")
own("/.config/hypr/custom/rules.lua", require, "custom.rules")
own("/.config/hypr/custom/keybinds.lua", require, "custom.keybinds")

-- nwg-displays support --
own("/.config/hypr/workspaces.lua", require, "workspaces")
own("/.config/hypr/monitors.lua", require, "monitors")

-- Shell overrides --
try(require, "hyprland.shellOverrides.main")

-- Your own settings, last so they win (updates never touch this file) --
own("/.config/nexusos/my/hyprland.lua", dofile, HOME .. "/.config/nexusos/my/hyprland.lua")

if #errors > 0 then error(table.concat(errors, "\n"), 0) end
