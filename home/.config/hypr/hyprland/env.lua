local home_dir = os.getenv("HOME")

-- Wayland
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")

-- Applications
-- NexusOS: dedupe. This runs on every config reload and hl.env changes our own environment, so
-- plain prepending grew the list each reload (hundreds of entries made GTK4 apps hang at startup
-- scanning icon themes).
do
    local dirs, seen = {}, {}
    local function add(d) if d ~= "" and not seen[d] then seen[d] = true; dirs[#dirs + 1] = d end end
    for _, d in ipairs({ home_dir .. "/.local/share/flatpak/exports/share", "/var/lib/flatpak/exports/share", "/usr/local/share", "/usr/share" }) do add(d) end
    for d in string.gmatch(os.getenv("XDG_DATA_DIRS") or "", "[^:]+") do add(d) end
    hl.env("XDG_DATA_DIRS", table.concat(dirs, ":"))
end

-- Themes
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct") -- NexusOS: was "kde" (Plasma removed)
-- hl.env("XDG_MENU_PREFIX", "plasma-") -- NexusOS: Plasma removed

-- Virtual environment
hl.env("NEXUS_VIRTUAL_ENV", home_dir .. "/.local/state/quickshell/.venv")
