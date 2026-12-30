

-- Mac/Windows-style free windows. Every app opens floating, centered, a comfortable size;
-- drag it anywhere by its title bar (or SUPER + drag anywhere on it). SUPER+ALT+Space tiles one again.
NXTILE = NXTILE or { waiting = {} }
NXTILE.float_rule = hl.window_rule({ name = "nexus-float-all", match = { class = ".*" }, float = true })   -- off while windows tile (custom/tiling.lua)
-- The default size is only for normal app windows: apps with their own size in hyprland/rules.lua (pavucontrol,
-- nm-connection-editor, KDE portal, Zotero), auth prompts / pickers, modal dialogs (keep the size they ask for),
-- picture-in-picture (25 %, bottom-right) and the browser's "… is sharing your screen" bar are excluded.
-- windows keep the size they ask for, capped to the screen (GNOME/mutter and macOS honour the client's
-- size; Hyprland wiki window_w/window_h size expressions). Only windows that ask for a tiny or no size (under
-- 100 x 60) get the 62 % x 68 % default. Height: 144 = the bar (40) and our title bar (48) above, and as much below, so a
-- centred window has its title bar clear of the bar at every scale; custom/room.lua sees to the rest (keyboard on the screen).
hl.window_rule({ name = "nexus-float-size", match = { class = "negative:^(pavucontrol|org\\.pulseaudio\\.pavucontrol|nm-connection-editor|org\\.freedesktop\\.impl\\.portal\\.desktop\\.kde|Zotero|xdg-desktop-portal-gtk|xdg-desktop-portal-hyprland|hyprland-share-picker|hyprpolkitagent|polkit-.*|org\\.kde\\.polkit-kde-authentication-agent-1|lxqt-policykit-agent|gcr-prompter|pinentry-.*|nm-openconnect-auth-dialog)$", title = "negative:^(([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture).*|.*is sharing (a window|your screen).*)$", modal = false }, size = { "(window_w<100||window_h<60)?(monitor_w*0.62):min(window_w,monitor_w*0.94)", "(window_w<100||window_h<60)?(monitor_h*0.68):min(window_h,monitor_h-144)" } })
-- Quick preview (Space in Files): it maps tiny and grows later, which a floating window here does not follow,
-- so it opens at a comfortable size in the middle, like Quick Look.
hl.window_rule({ name = "nexus-preview", match = { class = "^(org\\.gnome\\.NautilusPreviewer)$" }, size = { "monitor_w*0.6", "monitor_h*0.72" }, center = true })
-- only X11 apps are centred by rule. Hyprland already centres every new Wayland window in the work
-- area (after the size rule) and puts a dialog over the middle of its PARENT (GNOME/mutter, macOS); this rule on
-- every window had moved each dialog to the middle of the screen, away from the window it belongs to.
hl.window_rule({ name = "nexus-float-center", match = { xwayland = true, title = "negative:^(([Pp]icture[-\\s]?[Ii]n[-\\s]?[Pp]icture).*|.*is sharing (a window|your screen).*)$" }, center = true })
-- Screen sharing bar (Brave/Chromium "… is sharing your screen", Stop sharing / Hide): hyprland/rules.lua pins it
-- at the bottom centre, right on top of the dock. Top centre under the bar instead (macOS shows the indicator up there).
hl.window_rule({ name = "nexus-share-bar", match = { title = ".*is sharing (a window|your screen).*" }, move = { "(monitor_w*.5-window_w*.5)", "52" }, no_initial_focus = true })

-- Opaque surfaces, no glass (DESIGN.md "Windows", RULES-consistency): no compositor blur behind shell layers.
-- hyprland/rules.lua blurs every quickshell:* layer (+ popups); these later rules switch that off, so damaged
-- opaque layers (bar, OSD, notifications, overlays) no longer force full-screen blur passes. Only the dock keeps glass.
hl.layer_rule({ name = "nexus-noblur-qs", match = { namespace = "quickshell:.*" }, blur = false })
hl.layer_rule({ name = "nexus-noblur-qs-popups", match = { namespace = "quickshell:.*" }, blur_popups = false })
-- Spotlight: opaque panel (Tokens.m3background), so no blur / xray / ignore_alpha
hl.layer_rule({ match = { namespace = "spotlight" }, no_anim = true }) -- the panel animates itself (QML); a compositor fade on top only delays the first visible frame

-- Dock: opaque now (Dock.qml glassColor = m3surfaceContainerLow, no glass), so no compositor blur either:
-- with it, Hyprland rebuilt the full-screen xray blur buffer (2 passes) on every wallpaper repaint for a panel that hides it.

-- desktop widgets animate themselves; Hyprland layer anim on resize looked like a snap from the top-left
hl.layer_rule({ match = { namespace = "nexus-widget" }, no_anim = true })

-- Glitch class fix (layer surfaces that animate themselves): Hyprland's layersIn/Out (popin + fade) played on top of
-- the shell's own motion, so these surfaces popped/scaled twice (or a full-screen scrim zoomed from 95 %).
-- The shell animates each of them in QML; the compositor maps / unmaps them instantly.
for _, ns in ipairs({
    "quickshell:popup",            -- bar hover cards (StyledPopup: own fade, fixed full-screen surface)
    "quickshell:onScreenDisplay",  -- OSD: own drawer slide out of the bar
    "quickshell:notificationPopup", -- cards slide / spring in themselves
    "quickshell:cheatsheet",       -- own scrim fade + card scale
    "nexus-focus",                 -- focus-mode scrim: own fade + hole morph
    "nexus-night-server",          -- own scene fade
    "nexus-widget-store",          -- own sheet slide
    "nexus-lock-preview",          -- the lock surface plays its own enter animation
    "nexus:display-identify",      -- own badge fade
    "nexus-living",                -- living desktop (bottom layer): own fades
    "quickshell:screenCorners",    -- two flat strips: zoomed in they were a black bar across the screen's edge
    "quickshell:setupSwitcher",    -- own scrim fade + shift
    "nexus-setup-sheet",           -- the card turns in at its own place
}) do
    hl.layer_rule({ name = "nexus-noanim-" .. ns:gsub("[^%w]", "-"), match = { namespace = "^" .. ns .. "$" }, no_anim = true })
end

-- window manners (dialogs follow / stay above their parent, attention, bell, minimized restore)
if is_file_exists(HOME .. "/.config/hypr/custom/wm.lua") then
    require("custom.wm")
end
if is_file_exists(HOME .. "/.config/hypr/custom/tiling.lua") then
    require("custom.tiling")     -- floating or tiling windows (SUPER+Y)
end

-- setups of glass name their layers nexus-setup-*-blur: blurred where the layer is at least half opaque
hl.layer_rule({ name = "nexus-setup-blur", match = { namespace = "^nexus-setup-.*-blur$" }, blur = true, ignore_alpha = 0.5 })

-- NexusOS styles: the active style's look (rounding, borders, gaps, blur, shadow, title bar, layer blur).
-- GENERATED by ~/.config/nexusos/theme/apply-style.sh; the default style "nexusos" leaves it empty. Keep this last.
if is_file_exists(HOME .. "/.config/hypr/custom/theme.lua") then
    require("custom.theme")
end
