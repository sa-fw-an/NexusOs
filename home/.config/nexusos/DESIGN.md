# NexusOS design rules (every shell surface, widget, popup, app theme)

Name: always "NexusOS" (never illogical-impulse / end-4 / ii / other distro or shell names).

Look: the family of the desktop cookie clock and the lock screen.
- Shapes: Material 3 expressive: cookie / sine-edged circles, bubbles and pills for small accents; cards with radius 12-16; hairline 1 px borders (onSurface at 8-12 %); no gradients, glow or heavy shadows (one soft shadow max, or the "Ink" skin's hard offset).
- Type: Google Sans Flex for UI and titles (one font everywhere: shell, GTK, Qt, title bars; set in Settings → Typography, pushed to apps by ~/.local/bin/nexus-font-apply), Google Sans Flex / lock-screen fonts for big numerals, JetBrains Mono Nerd Font for code and terminal; Material Symbols Rounded icons.
- Colour: only the shell's Appearance / m3 colour roles (wallpaper or preset driven via matugen); follow light/dark; never hard-code hex except inside a named preset.
- Motion: 120-260 ms, OutCubic / emphasized easing, springs for morphing shapes; values morph rather than jump; staggered entrances; animate only while visible.
- Behaviour: opens on the screen the user is on (services/ActiveScreen.qml); Esc closes; keyboard first; never steals focus from fullscreen apps.
- Cost: no polling while hidden; one shared source per data type (AudioLevels, ResourceUsage, Network, Battery services).
- Server safety: the UI never stops sshd / NetworkManager / cloudflared without a confirm step; RDP outputs (RDP-N) are virtual: never mirrored, disabled or arranged.

## Visual QA (mandatory for every UI change)
After each change: screenshot (grim -o <active output>), crop at 2x, and check before moving on:
- alignment to a 4/8 px grid, shared baselines, equal column widths, consistent insets (nothing touching or sticking out of an edge);
- spacing rhythm 16/12/8, no dead empty areas, no lonely elements;
- clipping and overlap (popups must never cover other bar groups or text);
- contrast in dark AND light (text >= 4.5:1, icons >= 3:1), icon sizes consistent;
- graphs/visualisers filled and scaled sensibly (no empty boxes with a tiny spike);
- motion smooth (no jitter), shapes clean and symmetric (no ragged edges).
Compare against the lock screen and cookie clock polish. Include before/after crops in reports.

## Inspiration board (~/.config/nexusos/inspiration/) - take the feeling, never copy
- 3baa7121: expandable media popup from the bar (player tabs, circular visualiser, output picker) -> Dynamic Island card.
- 709227a2: compact card stack beside a huge stacked clock -> widget set density.
- 08388ad5: chunky pixel wordmark terminal splash -> NexusOS pixel logo (done).
- 2f96fea8: clock-dropdown dashboard with tabs, calendar, user card, vertical mini sliders -> Dashboard.
- 3adca785: settings with profile card, collapsible nav, theme preset gallery -> Settings.
- 835682aa: monochrome ink-on-paper retro window widgets -> "Ink" skin + Ink preset.
- fe318edf: notch dashboard with pill toggles + chevrons, notifications, kanban, vertical gauges -> Dashboard.
- 7f0ea5af: dynamic island, raycast, living desktop, advanced mission control -> roadmap.
What "cool" means here: generous but tight spacing, big confident numerals, one strong accent, soft depth, playful motion that never jitters, every element aligned.

### Board
- 2c93fcfb / 4b341a33 / 9d5f6d24: desktop "terminal-art" layout: big gradient audio visualiser panel, btop-style monitor panes with fine dotted graphs, boxed fastfetch with icon labels + colour dots. -> Beat widget large size with accent->tertiary gradient bars; Vitals "graph" size with fine history graphs; fastfetch boxed layout.
- ec9a7208: calm pastel light setup: power menu as a row of big round tonal buttons, quick-settings panel (profile header, media, notifications with clear-all, filled tonal toggle tiles). -> light mode quality bar; power menu row style.
- b4d58541: quick-settings card: profile header with lock/power/settings/edit icons, sliders, 2-col tiles with a filled icon square + title/subtitle (network, battery, bluetooth, disks, audio, mic). -> right sidebar quick settings.
- 8849ecc1 / 714c4108 / d91331f8: clock-dropdown dashboard: stacked clock with dots, weather, user card, calendar with event dots, three vertical sliders, media card with circular progress ring around round art. -> Dashboard Overview.
- 534817ed: control centre with a left icon rail (home, audio, display, network, bluetooth, weather, calendar, notifications), hero profile banner over blurred wallpaper, media + clock cards, toggle tiles. -> Dashboard/quick-settings navigation idea.
- 0119dcaf: launcher with a blurred wallpaper strip and a vertical category rail. -> Spotlight apps view.
- (wallpaper grid image) notch wallpaper picker with search, light/dark toggle and scheme selector ("Tonal Spot"). -> Dashboard Wallpapers tab.
Unifying rule: one card language (radius 16, tonal surfaces, icon in a filled tonal square/cookie, title + subtitle), one accent, same sliders everywhere, same tile component everywhere.

## No redundant information (same fact shown twice on the same screen at the same time)
- Each fact has one primary home per surface: bar = glanceable status (time, workspaces, island, tray, battery icon, network icon); desktop widgets = rich detail; dashboard/quick settings = controls.
- If a desktop widget shows CPU/RAM, the bar's resources group hides (setting: "Hide bar resources when a Vitals/Server widget is on the desktop", default on). Same for weather (bar weather pill hides when Sky widget is on), clock (desktop Big Time / cookie clock: don't also show seconds in the bar), media (only the island shows now-playing; no second media label in the bar).
- Inside one card: never repeat a value (e.g. title shows "Up 44 min" AND a row "Uptime 44 min"); never label + icon + caption saying the same word; no "Running" text next to a green "running" dot when the dot alone + tooltip is clear.
- Popups opened from an element must not repeat what that element already shows; they add detail.

## THE NexusOS language = the cookie clock + lock screen (user's #1 feedback)
Everything must look like a sibling of the desktop cookie clock and the lock screen:
- Silhouettes are Material shapes (cookie, sine-cookie, clover, flower, sunny, puffy, pill) from modules/common/widgets/shapes/material-shapes.js, not rectangles with a small badge. Cards are optional ("Cookie" skin floats shapes on the wallpaper like the clock).
- Reuse the real components: MaterialCookie, SineCookie, MaterialShape, MaterialShapeWrappedMaterialSymbol, MaterialLoadingIndicator, morph.js, the clock's BubbleDate / HourMarks / TimeColumn, the lock's PasswordChars morphing.
- Motion: shape-to-shape morphs on state change, springy numbers, gentle cookie rotation like the clock, a staggered entrance on show and after unlock (GlobalStates.justUnlocked), 60 fps via Shape/ShapePath or layer-cached items; never Canvas repaint per frame.
- Colour and type exactly like the clock: primaryContainer/secondaryContainer cookies, onX text, the clock numeral font.
- Review test: screenshot next to the cookie clock at 2x. If it doesn't obviously belong to the same family, it isn't done.

## Inventions backlog (NexusOS originals, sparked by the board; re-read the board every pass for more)
1. Cookie Pulse: every cookie on screen (clock, widgets, island art) breathes very slightly with the music bass, synchronised, only while audio plays. One shared AudioLevels value.
2. Server Heartbeat: a tiny cookie in the bar that beats on each SSH/RDP/tunnel packet burst. It flashes the accent when someone connects and turns grey if the tunnel drops. The home server feels alive.
3. Morph states everywhere: one shape per state, shared by island, widgets and lock: sunny = good, clover = notification, puffy = busy, pill = progress, cookie-9 = charging. You learn the meaning by shape.
4. Clock-to-Dashboard morph: clicking the bar clock makes the desktop cookie clock fly up and become the Dashboard's clock tile (shared-element transition, like the unlock "clock flying home").
5. Unlock bloom: after unlock, widgets arrive in a ripple outward from the fingerprint or password point (distance-based stagger).
6. Living wallpaper grade: time-of-day tint plus a soft "breathing" vignette while music plays, paused on fullscreen.
7. Focus mode: one key dims everything except the focused window and turns the island into a pomodoro ring; widgets fold into tiny cookies at the edge.
8. Night server mode: when the lid is closed or after 1 a.m. idle, the RDP desktop shows a calm "server dashboard" scene (clients, temperature, uptime) instead of busy widgets. Cheap and readable.
9. Boxed fastfetch v2: pixel NexusOS logo with box-drawn sections and colour dots in theme colours (board 4b341a33/534817ed feel).
10. Btop-grade Vitals graphs: dotted fine history in the clock's colours (board 2c93fcfb/4b341a33), as Vitals "Graphs" size.
11. Gradient Beat wall: the large Beat panel's bars fall from accent into tertiary, with a soft reflection (board 2c93fcfb), cookie-capped bars.
12. Quick settings tiles: filled tonal icon squares with title and subtitle (board b4d58541, ec9a7208), with cookie icons on active tiles.
13. Power row: a big round tonal row (lock, logout, sleep-disabled shown as a server badge, restart, shutdown) that morphs from the power icon (board ec9a7208).
14. Wallpaper picker in the Dashboard with a matugen scheme selector and a live preview wipe (board wallpaper grid).
15. Command palette rail: Spotlight's category rail with the current wallpaper, blurred, behind it (board 0119dcaf).

## Shared-file rule
modules/common/Config.qml, GlobalStates.qml, Appearance.qml and keybinds.lua are shared by every agent. Always re-read the live file right before editing and apply a minimal in-place edit (sed/python patch of only your lines); never write a whole-file copy from an older snapshot. After saving, grep that other agents' recent keys are still present.

## Reload budget (heat)
Each nexus reload costs ~10 CPU-seconds and rebuilds every window (136 reloads in 2 h overnight). Rules: stage and lint in a copy; deploy at most once per 5 minutes per agent, all files of an iteration in one atomic batch + one touch. Visual checks via IPC states, not via repeated redeploys. Never call `bar close` (it hides the whole bar); always restore anything you open.
Animated content lives in small layer windows, never inside the full-screen background/wallpaper window. Prefer stepped updates (≤15–20 fps) for continuous motion; no `layer.enabled` on animated items.
Log reading: `qs -c nexus log` decodes the entire binary log (tens of MB after a night of reloads) and burns ~100 % CPU each call. Always use `qs -c nexus log -t 200` (tail) and at most once per deploy; never in polling loops; never `-f` left running.

## Windows (one window design everywhere = the Settings window)
Reference: NexusOS Settings (`modules/settings/SettingsApp.qml` header). Every app window has exactly ONE header that looks like it:
- 48 px tall, same surface as the window (m3 `background`); title Google Sans Flex 17 px Medium, `on_background`, on the LEFT;
- on the RIGHT minimize (`remove`), maximize (`open_in_full`) and close (`close`), plain 20 px icons in 34 px round buttons; hover = tonal (on_background ~10 %), close hover = error_container (80 %); 
Who draws the header (one rule set, `~/.config/hypr/custom/termbar.lua`):
- **Apps with their own header (CSD)** get no compositor bar (`hyprbars:no_bar` rules in termbar.lua; windows without a bar carry the tag `nx-nobar` or `nx-csd`): every libadwaita / libhandy app (found when its window opens), all `org.gnome.*`, Mission Center, SongRec, swappy, plus Settings itself, Steam, portals/auth prompts, PiP and fullscreen windows. Their header is styled like Settings by `~/.config/gtk-4.0/nexus.css` / `gtk-3.0/nexus.css` ("Window chrome" section); buttons from `gtk-decoration-layout=:minimize,maximize,close` (both settings.ini) + gsettings `button-layout ':minimize,maximize,close'`: the same three controls as every other window. Minimize works through the NexusOS `xdgminimize` Hyprland plugin (~/src/nexus-hyprplugins/xdgminimize, loaded by hypr/custom/minimize.lua, rebuilt by nexus-update): it advertises the xdg minimize capability and forwards set_minimized to `window.minimize`, which minimize.lua handles like SUPER+H (special:minimized). Hyprland tells every app it is maximized (so `window-restore-symbolic` is drawn as open_in_full) and treats any (un)maximize request as a toggle; CSD classes are excluded from the global `suppress-maximize-events` rule (hyprland/rules.lua) so their maximize works. GTK cannot left-align its header title with CSS (libadwaita centres it); button icons = `window-{close,maximize,restore}-symbolic` in the NexusOS icon theme (`~/.config/nexusos/theme/nexus-icons.py`).
- **Everything else** (kitty, Qt apps, mpv, Brave with the system title bar: `browser.custom_chrome_frame = false`, ...) gets the hyprbars bar configured in termbar.lua: `bar_height 48`, `bar_text_font "Google Sans Flex, Material Symbols Rounded"`, `bar_text_size 17` (Hyprland renders it as absolute px), medium, left, padding 12, buttons 34 px with 8 px gaps.
Colours: one source. `NEXUS_BAR` {bar, text, icon, hover, danger} in `hypr/hyprland/colors.lua` (matugen template `~/.config/matugen/templates/hyprland/colors.lua`); buttons/colours are applied ONLY by `NEXUS_BAR_APPLY()` in termbar.lua, which `scripts/colors/hypr_live_colors.sh` calls on every theme/mode change (live, no reload). GTK colours: matugen `gtk-{3,4}.0/gtk.css` (bg = background, content = surface_container_low, cards = surface_container); Qt: qt6ct NexusOS scheme (Window = background); kitty background = background, so bar and content never show a seam.
- No dimming of inactive windows (`decoration.dim_inactive = false`, hypr/custom/general.lua): Hyprland dims the window but not its hyprbars bar, which showed a seam in light mode.
- Opaque everywhere: kitty `background_opacity 1.0` (applycolor.sh), no compositor blur behind shell layers (only the dock keeps glass).
- One font: Settings → Typography fonts are pushed to GTK, Qt (qt6ct [Fonts]), hyprbars (hyprland/fonts.lua) and kitty by `~/.local/bin/nexus-font-apply`.
- Theme files are written atomically (`~/.local/bin/nexus-atomic-write`: tmp + fsync + rename); nexus-smoke "theme-files" fails on NUL padding or unbalanced CSS.
- Mode lives only in gsettings (color-scheme + gtk-theme); settings.ini has no theme / prefer-dark keys.
- New floating windows cascade +32/+32 from a window already at their spot (wrapping to the work area's top-left), like macOS / Win11; the first one on a desktop is centred (`hypr/custom/cascade.lua`).
Adding an app: if it draws its own header bar, add its class to `nexus-nobar-csd` (and the copy in `~/.config/quickshell/mission/shell.qml` `noBarClass`); otherwise do nothing. Never add another title-bar style, colour set or button set.
