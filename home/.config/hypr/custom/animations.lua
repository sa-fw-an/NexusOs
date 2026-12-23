-- crisp, Mac-like motion.
-- Springs are near-critically damped (zeta ~0.95): they start fast, settle softly with no visible
-- wobble and are ~90% done in ~150 ms, fully settled in ~250 ms. They are velocity-aware, so an
-- interrupted animation (e.g. reopening a closing window) stays fluid.
-- Exits are short ease-out curves: things start leaving on the very next frame.
-- Hyprland 0.55/0.56 read the key as "dampening", 0.57 as "damping": both are set
hl.curve("nxSpring", { type = "spring", mass = 1, stiffness = 300, damping = 33, dampening = 33 })   -- windows open
hl.curve("nxSnappy", { type = "spring", mass = 1, stiffness = 360, damping = 36, dampening = 36 })   -- workspaces / moves / zoom
hl.curve("nxGentle", { type = "spring", mass = 1, stiffness = 260, damping = 31, dampening = 31 })   -- special workspace / layers
hl.curve("nxFade",   { type = "bezier", points = { { 0.25, 0.1 }, { 0.25, 1.0 } } }) -- ease (CSS default)
hl.curve("nxOut",    { type = "bezier", points = { { 0.2, 0.0 }, { 0.0, 1.0 } } })   -- exits: ease-out, starts immediately

-- P2 (NexusOS motion): base speeds (Hyprland speed = deciseconds). NX_ANIM_APPLY(scale) re-registers every
-- animation with speed x scale, so Settings > Typography & motion > Animation speed slows / speeds windows and
-- workspaces with the shell (one tempo). settings-ui.lua calls it at startup; Settings calls it live (hyprctl eval).
-- Reduce motion is separate: animations.enabled = false (Settings, HyprSettings.setReduceMotion).
NX_ANIMS = {
    -- windows
    { leaf = "windowsIn",   enabled = true, speed = 3,   spring = "nxSpring", style = "popin 92%" },
    { leaf = "windowsOut",  enabled = true, speed = 1.6, bezier = "nxOut",    style = "popin 94%" },
    { leaf = "windowsMove", enabled = true, speed = 3,   spring = "nxSnappy", style = "slide" },
    { leaf = "fadeIn",      enabled = true, speed = 1.8, bezier = "nxFade" },
    { leaf = "fadeOut",     enabled = true, speed = 1.5, bezier = "nxOut" },
    { leaf = "fadeSwitch",  enabled = true, speed = 2,   bezier = "nxFade" },
    { leaf = "fadeDim",     enabled = true, speed = 2.5, bezier = "nxFade" },
    { leaf = "border",      enabled = true, speed = 3,   bezier = "nxFade" },
    -- shell layers (bar popups, sidebars, notifications); Spotlight/Mission animate themselves (no_anim)
    { leaf = "layersIn",       enabled = true, speed = 2.5, spring = "nxGentle", style = "popin 95%" },
    { leaf = "layersOut",      enabled = true, speed = 1.5, bezier = "nxOut",    style = "popin 96%" },
    { leaf = "fadeLayersIn",   enabled = true, speed = 1.6, bezier = "nxFade" },
    { leaf = "fadeLayersOut",  enabled = true, speed = 1.4, bezier = "nxOut" },
    -- desktops
    { leaf = "workspaces",          enabled = true, speed = 3,   spring = "nxSnappy", style = "slide" },
    { leaf = "specialWorkspaceIn",  enabled = true, speed = 2.5, spring = "nxGentle", style = "slidevert" },
    { leaf = "specialWorkspaceOut", enabled = true, speed = 1.8, bezier = "nxOut",    style = "slidevert" },
    { leaf = "zoomFactor",          enabled = true, speed = 2.5, spring = "nxSnappy" },
}
function NX_ANIM_APPLY(scale)
    scale = tonumber(scale) or 1
    if scale < 0.25 then scale = 0.25 elseif scale > 3 then scale = 3 end
    NX_ANIM_SCALE = scale
    for _, a in ipairs(NX_ANIMS) do
        local spec = {}
        for k, v in pairs(a) do spec[k] = v end
        spec.speed = a.speed * scale
        hl.animation(spec)
    end
end
NX_ANIM_APPLY(NX_ANIM_SCALE or 1)

-- keep 60 fps on the Intel UHD 620: lighter blur (looks the same on glass), smooth resizes/drags
hl.config({
    decoration = { blur = { size = 8, passes = 2 }, shadow = { range = 16 } },
    misc = { animate_manual_resizes = true, animate_mouse_windowdragging = false },
})
