
-- Spotlight (qs -c spotlight, ~/.config/quickshell/spotlight)
-- started once the login burst has settled (>= 8 s, CPU < 40 %), not with everything else.
-- Not niced: apps launched from Spotlight inherit its priority.
hl.on("hyprland.start", function() hl.exec_cmd("$HOME/.local/bin/nexus-late-start 8 $HOME/.local/bin/nexus-qs-env qs -c spotlight") end)

-- NexusOS boot splash: continue the Plymouth animation in-session, drawn above the
-- session lock until the NexusOS lock screen is ready (ended by boot-lock-guard.sh)
hl.layer_rule({ match = { namespace = "nexus-splash" }, above_lock = 1, no_anim = true })
if is_file_exists("/var/lib/nexus-splash/assets/static.png") then
    hl.on("hyprland.start", function() hl.exec_cmd("qs -c nexus-splash") end)
end

-- NexusOS boot lock: the shell locks itself at session start (lock.launchOnStartup);
-- this guard falls back to hyprlock if that lock has not engaged within ~20 s.
hl.on("hyprland.start", function() hl.exec_cmd("$HOME/.config/hypr/custom/scripts/boot-lock-guard.sh") end)

-- NexusOS lock curtain: the lock first covers the screen with its blurred scene
-- (a normal overlay layer: Hyprland keeps drawing those while the lock is pending,
-- unlike above_lock layers), so the desktop never flashes on lock
hl.layer_rule({ match = { namespace = "nexus-lock-curtain" }, no_anim = true })
