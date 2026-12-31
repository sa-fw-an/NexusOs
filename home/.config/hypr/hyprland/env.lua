local home_dir = os.getenv("HOME")

-- Wayland
hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")

-- Applications
-- dedupe. This runs on every config reload and hl.env changes our own environment, so
-- plain prepending grew the list each reload (hundreds of entries made GTK4 apps hang at startup
-- scanning icon themes).
do
    local dirs, seen = {}, {}
    local ours = home_dir .. "/.local/share/nexusos/session" -- last: "App finder" for files no program knows, in this session only (GNOME and KDE do not look there)
    local function add(d) if d ~= "" and not seen[d] then seen[d] = true; dirs[#dirs + 1] = d end end
    for _, d in ipairs({ home_dir .. "/.local/share/flatpak/exports/share", "/var/lib/flatpak/exports/share", "/usr/local/share", "/usr/share" }) do add(d) end
    for d in string.gmatch(os.getenv("XDG_DATA_DIRS") or "", "[^:]+") do if d ~= ours then add(d) end end
    add(ours)
    hl.env("XDG_DATA_DIRS", table.concat(dirs, ":"))
end

-- Themes
hl.env("QT_QPA_PLATFORM", "wayland;xcb")
-- Qt apps use qt6ct + Darkly with the NexusOS palette (no Plasma); colours written by
-- ~/.config/nexusos/theme/nexus-qt.py into ~/.config/qt6ct/colors/NexusOS.conf
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")

-- Virtual environment
hl.env("NEXUS_VIRTUAL_ENV", home_dir .. "/.local/state/quickshell/.venv")
