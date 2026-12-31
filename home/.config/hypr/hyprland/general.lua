-- MONITOR CONFIG
-- Any display: preferred mode, placed to the right, scale picked from its pixel density.
-- The built-in panel stays at 100% unless it is a high-density one. Arrangements made in Settings → Displays override these
-- (both: custom/displays.lua).
hl.monitor({
    output = "",
    mode = "preferred",
    position = "auto",
    scale = "auto"
})
for _, name in ipairs({ "eDP-1", "eDP-2", "LVDS-1", "DSI-1" }) do
    hl.monitor({ output = name, mode = "preferred", position = "auto", scale = 1 })
end

-- Mac-style: 3 fingers left/right = switch desktop, 3 fingers up = Mission Control
hl.gesture({
    fingers = 3,
    direction = "horizontal",
    action = "workspace"
})
-- no 3-finger pinch (zoom is the apps' own 2-finger pinch)
hl.gesture({
    fingers = 4,
    direction = "horizontal",
    action = "workspace"
})

hl.config({
    gestures = {
        workspace_swipe_distance = 700,
        workspace_swipe_cancel_ratio = 0.2,
        workspace_swipe_min_speed_to_force = 5,
        workspace_swipe_direction_lock = true,
        workspace_swipe_direction_lock_threshold = 10,
        workspace_swipe_create_new = true
    },
    general = {
        -- Gaps and border
        gaps_in = 4,
        gaps_out = 5,
        gaps_workspaces = 50,

        border_size = 2,

        col = {
            active_border = "rgba(0DB7D455)",
            inactive_border = "rgba(31313600)"
        },
        -- Drag any edge or corner to resize. The strip outside a window that belongs to its edge is as wide as in
        -- Windows (8) and near GNOME (10); it lies over the windows behind, and with 15 half of what a cascaded one shows was dead.
        resize_on_border = true,
        extend_border_grab_area = 8,
        hover_icon_on_border = true,

        no_focus_fallback = true,
        allow_tearing = true, -- This just allows the `immediate` window rule to work
        snap = { -- to the edges of the screen and of other windows while dragging
            enabled = true,
            window_gap = 12,
            monitor_gap = 12,
            respect_gaps = true
        }
    },
    decoration = {
        -- 2 = circle, higher = squircle, 4 = very obvious squircle
        -- Round corners, no squircles.
        rounding_power = 2.5,
        rounding = 18,

        blur = {
            enabled = true,
            xray = true,
            special = false,
            new_optimizations = true,
            size = 8, -- light enough for 60 fps on integrated graphics, and looks the same on glass
            passes = 2,
            brightness = 1,
            noise = 0.05,
            contrast = 0.89,
            vibrancy = 0.5,
            vibrancy_darkness = 0.5,
            popups = false,
            popups_ignorealpha = 0.6,
            input_methods = true,
            input_methods_ignorealpha = 0.8
        },
        shadow = {
            enabled = true,
            range = 16,
            offset = {0, 2},
            render_power = 4,
            color = "rgba(00000020)"

        },
        -- Every window stays one flat surface: the title bar would not be dimmed with it, which showed as a seam (DESIGN.md "Windows")
        dim_inactive = false,
        dim_strength = 0.05,
        dim_special = 0.2
    },
    animations = {
        enabled = true
    },
    dwindle = {
        preserve_split = true,
        smart_split = false,
        smart_resizing = false
    },
})
require("custom.animations")

local kb_layout, kb_variant = system_keyboard()
hl.config({
    input = {
        kb_layout = kb_layout,
        kb_variant = kb_variant,
        numlock_by_default = false, -- some laptops have a keypad on U/I/O/J/K/L/M: with Num Lock on, those keys type digits
        repeat_delay = 400, -- 250 doubled letters four times as often (public data of 3257 typists)
        repeat_rate = 35,

        follow_mouse = 1,
        off_window_axis_events = 2,

        touchpad = {
            natural_scroll = true,
            disable_while_typing = true,
            clickfinger_behavior = true,
            scroll_factor = 0.5 -- calmer than the 1 of Hyprland
        }
    },

    misc = {
        -- no reload by itself when a config file changes: Settings applies changes live (hyprctl eval), and a full
        -- reload lays out every screen and the wallpaper again. Use hyprctl reload by hand.
        disable_autoreload = true,
        disable_hyprland_logo = true,
        disable_splash_rendering = true,
        vrr = 0,
        mouse_move_enables_dpms = true,
        key_press_enables_dpms = true,
        animate_manual_resizes = true,
        animate_mouse_windowdragging = false,
        enable_swallow = false,
        swallow_regex = "(foot|kitty|allacritty|Alacritty)",
        on_focus_under_fullscreen = 2,
        allow_session_lock_restore = true,
        session_lock_xray = false, -- a locked screen shows the lock screen and nothing else
        initial_workspace_tracking = false,
        focus_on_activate = true
    },

    binds = {
        scroll_event_delay = 0,
        hide_special_on_workspace_change = true
    },

    cursor = {
        zoom_factor = 1,
        zoom_rigid = false,
        zoom_disable_aa = true,
        hotspot_padding = 1
    },

    xwayland = {
        force_zero_scaling = true
    }
})
do -- a dragged window keeps the point it was taken at; the option exists since Hyprland 0.57
    local maj, min = tostring(hl.version and hl.version() or ""):match("(%d+)%.(%d+)")
    if (tonumber(maj) or 0) > 0 or (tonumber(min) or 0) >= 57 then hl.config({ binds = { drag_center_window = false } }) end
end
