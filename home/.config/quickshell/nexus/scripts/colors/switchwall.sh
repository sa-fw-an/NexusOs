#!/usr/bin/env bash

QUICKSHELL_CONFIG_NAME="nexus"
XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
CONFIG_DIR="$XDG_CONFIG_HOME/quickshell/$QUICKSHELL_CONFIG_NAME"
CACHE_DIR="$XDG_CACHE_HOME/quickshell"
STATE_DIR="$XDG_STATE_HOME/quickshell"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHELL_CONFIG_FILE="$XDG_CONFIG_HOME/nexusos/config.json"
MATUGEN_DIR="$XDG_CONFIG_HOME/matugen"
terminalscheme="$SCRIPT_DIR/terminal/scheme-base.json"
# NexusOS fast light/dark: both palettes (all matugen outputs + material_colors.scss) are precomputed into
# $MODES_DIR/{dark,light}/ whenever the wallpaper/colour changes, so a mode toggle only copies cached files.
MODES_DIR="$STATE_DIR/user/generated/modes"
LOCK_FILE="$STATE_DIR/user/generated/.switchwall.lock"
VENV_DIR="$(eval echo "${NEXUS_VIRTUAL_ENV:-$STATE_DIR/.venv}")"

pre_process() {
    local mode_flag="$1"
    # Set GNOME color-scheme if mode_flag is dark or light
    # the light/dark mode lives ONLY in gsettings (color-scheme here, gtk-theme in gtk3_now; GTK reads them through the
    # settings portal). gtk-{3,4}.0/settings.ini carry no theme/prefer-dark keys, so light really reaches GTK3.
    # Written only when changed (omarchy-theme-set-gnome set_if_changed), so a repeat switch triggers no app restyle.
    set_if_changed() { [[ "$(gsettings get "$1" "$2" 2>/dev/null)" == "'$3'" ]] || gsettings set "$1" "$2" "$3"; }
    # GTK apps draw their own buttons and GNOME's default is only an X: minimise and maximise too, as every other window has.
    # Only over that default, never over a choice of yours.
    [[ "$(gsettings get org.gnome.desktop.wm.preferences button-layout 2>/dev/null)" != "'appmenu:close'" ]] || gsettings set org.gnome.desktop.wm.preferences button-layout ':minimize,maximize,close'
    if [[ "$mode_flag" == "dark" ]]; then
        set_if_changed org.gnome.desktop.interface color-scheme 'prefer-dark'
    elif [[ "$mode_flag" == "light" ]]; then
        set_if_changed org.gnome.desktop.interface color-scheme 'prefer-light'
    fi
    # the setting is the only place that remembers the mode, and gsettings is silent when the disk is full
    if [[ "$mode_flag" == dark || "$mode_flag" == light ]] && [[ "$(gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null)" != "'prefer-$mode_flag'" ]]; then
        notify-send -a NexusOS -i dialog-warning-symbolic "${mode_flag^} mode was not saved" "Is the disk full? At the next login it is as it was before."
    fi

    if [ ! -d "$CACHE_DIR"/user/generated ]; then
        mkdir -p "$CACHE_DIR"/user/generated
    fi
}

gtk3_now() { # GTK 3 programs: the new colours and mode as a theme with a name of its own, which open ones follow
    python3 "$XDG_CONFIG_HOME/nexusos/theme/nexus-gtk3.py" 9>&- >/dev/null 2>&1 &
}

icons_now() { # the icons get their colour while the terminal's is still being made: all change together
    python3 "$XDG_CONFIG_HOME/nexusos/theme/nexus-icons.py" 9>&- >/dev/null 2>&1 &
}

post_process() {
    local screen_width="$1"
    local screen_height="$2"
    local wallpaper_path="$3"

    # GTK, Qt and icons follow through the NexusOS app theme (~/.config/nexusos/theme)
    "$XDG_CONFIG_HOME/nexusos/theme/apply-app-theme.sh" 9>&- &
    "$SCRIPT_DIR/code/material-code-set-color.sh" 9>&- &
}

# ---------------------------------------------------------------- per-mode palette cache
read_config() { # one jq call for everything the cache key / fast path needs
    local IFS=$'\x1f'
    read -r CFG_WALL CFG_TYPE CFG_ACCENT CFG_APPS CFG_FORCEDARK CFG_HARMONY CFG_THRESH CFG_BOOST CFG_PRESET < <(jq -r '
        [.background.wallpaperPath, .appearance.palette.type, .appearance.palette.accentColor,
         .appearance.wallpaperTheming.enableAppsAndShell,
         .appearance.wallpaperTheming.terminalGenerationProps.forceDarkMode,
         .appearance.wallpaperTheming.terminalGenerationProps.harmony,
         .appearance.wallpaperTheming.terminalGenerationProps.harmonizeThreshold,
         .appearance.wallpaperTheming.terminalGenerationProps.termFgBoost,
         (if .appearance.palette.source == "preset" then (.appearance.palette.preset // "") else "" end)]
        | map(tostring) | join("\u001f")' \
        "$SHELL_CONFIG_FILE" 2>/dev/null)
}

resolve_mode_image() { # the -dark / -light variant of a wallpaper, if one exists (same rule as main)
    local img="$1" mode="$2"
    local dir="$(dirname "$img")" base="$(basename "$img")"
    local name="${base%.*}" ext="${base##*.}"
    name="${name%-dark}"; name="${name%-light}"
    if [[ -f "$dir/$name-$mode.$ext" ]]; then echo "$dir/$name-$mode.$ext"
    elif [[ -f "$dir/$name.$ext" ]]; then echo "$dir/$name.$ext"
    else echo "$img"; fi
}

colour_source() { # image that colours are generated from (first frame for videos)
    if is_video "$1"; then echo "$THUMBNAIL_DIR/$(basename "$1").jpg"; return; fi
    # matugen reads neither AVIF nor SVG, nor a picture of more than 512 MB unpacked: a small PNG of it, kept as long as the picture is the same
    local d="$STATE_DIR/user/generated/colour-source" f w=0 h=0
    case "${1,,}" in *.avif|*.svg) ;; *)
        read -r w h < <(magick identify -ping -format '%w %h\n' - 2>/dev/null < "$1")
        ((${w:-0} * ${h:-0} > 120000000)) || { echo "$1"; return; } ;;
    esac
    f="$d/$({ printf %s "$1"; stat -Lc ' %s %Y %Z' -- "$1"; } | md5sum | cut -c1-32).png"
    if [[ ! -s "$f" ]]; then
        mkdir -p "$d"
        magick -define jpeg:size=1920x1920 "-[0]" -auto-orient -resize '1920x1920>' "$f.$$.png" 2>/dev/null < "$1" && mv -f "$f.$$.png" "$f" || rm -f "$f.$$.png" "$f"
        ls -1t "$d"/*.png 2>/dev/null | tail -n +5 | xargs -r -d '\n' rm -f
    fi
    if [[ -s "$f" ]]; then echo "$f"; else echo "$1"; fi
}

cache_key() { # everything a cached palette depends on
    local mode="$1" src
    src="$(colour_source "$(resolve_mode_image "$CFG_WALL" "$mode")")"
    local tm
    tm=$(find "$MATUGEN_DIR" "$SCRIPT_DIR/generate_colors_material.py" "$SCRIPT_DIR/presets.json" "$SCRIPT_DIR/preset_theme.py" \
        "$terminalscheme" -type f -printf '%T@\n' 2>/dev/null | sort -n | tail -1)
    printf '%s\n' v2 "$src" "$(stat -c '%Y %s' "$src" 2>/dev/null)" "$CFG_TYPE" "$CFG_ACCENT" \
        "$CFG_FORCEDARK" "$CFG_HARMONY" "$CFG_THRESH" "$CFG_BOOST" "$tm" "preset=$CFG_PRESET"
}

list_templates() { # "name<TAB>output path" for every matugen template
    awk -F"['\"]" '/^\[templates\./ { n = $0; sub(/^\[templates\./, "", n); sub(/\].*/, "", n) }
        /^[[:space:]]*output_path/ { print n "\t" $2 }' "$MATUGEN_DIR/config.toml" | sed "s|\t~/|\t$HOME/|"
}

invalidate_caches() {
    rm -f "$MODES_DIR"/{dark,light}/key "$MODES_DIR"/{dark,light}/colors.json
}

save_cache() { # copy the live outputs of the mode just generated into its cache
    local mode="$1" key="$2" C="$MODES_DIR/$1" name out
    mkdir -p "$C/tpl"
    rm -f "$C/key"
    while IFS=$'\t' read -r name out; do
        [[ ! -f "$out" ]] || cp "$out" "$C/tpl/$name" || return 1 # a cut copy (full disk) would be used as this mode's colours
    done < <(list_templates)
    cp "$STATE_DIR/user/generated/material_colors.scss" "$C/material_colors.scss" || return 1
    cp "$STATE_DIR/user/generated/colors.json" "$C/colors.json.tmp" && mv "$C/colors.json.tmp" "$C/colors.json" || return 1
    printf '%s\n' "$key" > "$C/key"
}

# ---------------------------------------------------------------- colour presets
# appearance.palette.source = "preset" + appearance.palette.preset = <id from presets.json>: colours come from the
# preset (fixed surfaces + accents, per light/dark mode) instead of the wallpaper; a new wallpaper keeps them.
# Rendered through matugen (`matugen json`) + generate_colors_material.py, so every app recolours as usual.
preset_generate() { # mode, matugen config ("" = default), scss output, wallpaper (for templates/{{image}})
    local mode="$1" cfg="$2" out="$3" wall="$4" seed tmp term_mode="$1" rc=0
    [[ "$CFG_FORCEDARK" == "true" ]] && term_mode=dark
    seed="$(python3 "$SCRIPT_DIR/preset_theme.py" seed --preset "$CFG_PRESET" --mode "$mode")" || return 1
    tmp="$(mktemp -d)"
    if matugen color hex "$seed" --dry-run -j hex -m "$mode" --type scheme-tonal-spot --source-color-index 0 2>/dev/null \
        | python3 "$SCRIPT_DIR/preset_theme.py" json --preset "$CFG_PRESET" --mode "$mode" --image "$wall" > "$tmp/colors.json" \
        && matugen json "$tmp/colors.json" -m "$mode" ${cfg:+-c "$cfg"} >/dev/null 2>&1 \
        && "$VENV_DIR/bin/python3" "$SCRIPT_DIR/generate_colors_material.py" --color "$seed" --mode "$term_mode" \
            --scheme scheme-tonal-spot --termscheme "$terminalscheme" --blend_bg_fg \
        | python3 "$SCRIPT_DIR/preset_theme.py" scss --preset "$CFG_PRESET" --mode "$mode" --term-mode "$term_mode" > "$tmp/scss" \
        && [[ -s "$tmp/scss" ]]; then
        mv "$tmp/scss" "$out"
    else
        rc=1
    fi
    rm -rf "$tmp"
    return $rc
}

same_request() { # do the settings still ask for the colours this run was started for?
    local before="$CFG_WALL|$CFG_TYPE|$CFG_ACCENT|$CFG_PRESET"
    read_config
    [[ "$CFG_WALL|$CFG_TYPE|$CFG_ACCENT|$CFG_PRESET" == "$before" ]]
}

precompute_mode() { # generate a mode's outputs into its cache without touching the live files
    local mode="$1" type="$2" color_flag="$3" color="$4"
    local C="$MODES_DIR/$mode" T="$MODES_DIR/.$mode.tmp" key img src name out
    # one at a time: two wallpapers chosen within seconds shared $T and mixed their colours in the cache
    exec 7>"$STATE_DIR/user/generated/.precompute.lock"; flock 7
    same_request || return 0 # a newer change prepares its own
    key="$(cache_key "$mode")"
    img="$(resolve_mode_image "$CFG_WALL" "$mode")"
    src="$(colour_source "$img")"
    rm -rf "$T"; mkdir -p "$T/tpl"
    local margs=(--source-color-index 0) gargs=()
    if [[ "$color_flag" == "1" ]]; then
        margs+=(color hex "$color"); gargs=(--color "$color")
    elif [[ -z "$CFG_PRESET" ]]; then
        [[ -f "$src" ]] || return 1
        # a different -dark/-light variant image gets its own scheme detection
        if [[ "$CFG_TYPE" == "auto" && "$img" != "$CFG_WALL" ]]; then
            local t; t="$("$VENV_DIR/bin/python3" "$SCRIPT_DIR/scheme_for_image.py" "$src" 2>/dev/null | tr -d '\n')"
            [[ "$t" == scheme-* ]] && type="$t"
        fi
        margs+=(image "$src"); gargs=(--path "$src")
    fi
    margs+=(--mode "$mode" --type "$type" -c "$T/config.toml")
    if [[ "$CFG_FORCEDARK" == "true" ]]; then gargs+=(--mode dark); else gargs+=(--mode "$mode"); fi
    gargs+=(--scheme "$type" --termscheme "$terminalscheme" --blend_bg_fg)
    [[ "$CFG_HARMONY" != "null" && -n "$CFG_HARMONY" ]] && gargs+=(--harmony "$CFG_HARMONY")
    [[ "$CFG_THRESH" != "null" && -n "$CFG_THRESH" ]] && gargs+=(--harmonize_threshold "$CFG_THRESH")
    [[ "$CFG_BOOST" != "null" && -n "$CFG_BOOST" ]] && gargs+=(--term_fg_boost "$CFG_BOOST")
    awk -F"['\"]" -v T="$T/tpl" '/^\[templates\./ { n = $0; sub(/^\[templates\./, "", n); sub(/\].*/, "", n) }
        /^[[:space:]]*output_path/ { print "output_path = \x27" T "/" n "\x27"; next } { print }' \
        "$MATUGEN_DIR/config.toml" > "$T/config.toml"
    if [[ -n "$CFG_PRESET" ]]; then
        preset_generate "$mode" "$T/config.toml" "$T/material_colors.scss" "$CFG_WALL" || { rm -rf "$T"; return 1; }
    else
    matugen "${margs[@]}" >/dev/null 2>&1 || { rm -rf "$T"; return 1; }
    "$VENV_DIR/bin/python3" "$SCRIPT_DIR/generate_colors_material.py" "${gargs[@]}" > "$T/material_colors.scss" \
        || { rm -rf "$T"; return 1; }
    fi
    while IFS=$'\t' read -r name out; do
        [[ "$out" == "$STATE_DIR/user/generated/colors.json" ]] && cp "$T/tpl/$name" "$T/colors.json"
    done < <(list_templates)
    [[ -s "$T/colors.json" ]] || { rm -rf "$T"; return 1; }
    exec 9>"$LOCK_FILE"; flock 9 # a light/dark switch may be reading the cache
    same_request || { rm -rf "$T"; return 0; }
    mkdir -p "$C"; rm -f "$C/key"; rm -rf "$C/tpl"
    mv "$T/tpl" "$C/tpl"; mv "$T/material_colors.scss" "$C/material_colors.scss"; mv "$T/colors.json" "$C/colors.json"
    printf '%s\n' "$key" > "$C/key"
    rm -rf "$T"
}

icons_for_mode() { # NexusOS icon theme: folder tint uses the *fixed* colours, so a mode change usually
                   # only flips Inherits (Papirus <-> Papirus-Dark); regenerate only if the tint changed.
    local mode="$1" D="$HOME/.local/share/icons/NexusOS" tint inh
    tint=$(jq -r '[.primary_fixed_dim, .on_primary_fixed_variant] | join(" ")' "$STATE_DIR/user/generated/colors.json")
    if [[ -f "$D/index.theme" && -f "$D/.accent" && -f "$D/.nexus-tint" && "$(<"$D/.nexus-tint")" == "$tint" ]]; then
        if [[ "$mode" == "dark" ]]; then inh="NexusOS-Tela-dark,NexusOS-Tela,Papirus-Dark,breeze-dark,hicolor"; else inh="NexusOS-Tela,Papirus,breeze,hicolor"; fi
        sed "s/^Inherits=.*/Inherits=$inh/" "$D/index.theme" > "$D/index.theme.tmp" && mv "$D/index.theme.tmp" "$D/index.theme"
        python3 "$XDG_CONFIG_HOME/nexusos/theme/nexus-icons.py" use >/dev/null 2>&1 # the name for this mode: open apps follow
    else
        python3 "$XDG_CONFIG_HOME/nexusos/theme/nexus-icons.py" >/dev/null 2>&1 && printf '%s' "$tint" > "$D/.nexus-tint"
    fi
}

app_theme_for_mode() { # Qt (qt6ct + kdeglobals) and icons, after the palette is in place; latest toggle wins
    local mode="$1"
    exec 8>"$STATE_DIR/user/generated/.apptheme.lock"; flock 8
    [[ "$(gsettings get org.gnome.desktop.interface color-scheme)" == "'prefer-$mode'" ]] || return 0
    { icons_for_mode "$mode"; python3 "$XDG_CONFIG_HOME/nexusos/theme/nexus-qt.py" >/dev/null 2>&1; } & # Qt takes the icon name of the first
    "$XDG_CONFIG_HOME/nexusos/theme/nexus-brave.sh" >/dev/null 2>&1 & # Brave theme colour follows the mode too
    wait
}

fast_mode_switch() { # mode-only change with a valid cache: copy cached files, no matugen/python on the image
    local mode="$1" C="$MODES_DIR/$1" name out
    [[ -f "$C/key" && -f "$C/colors.json" && -d "$C/tpl" ]] || return 1
    [[ "$CFG_APPS" == "false" ]] && return 1
    # a -dark/-light wallpaper variant means the wallpaper itself changes: full path
    [[ "$(resolve_mode_image "$CFG_WALL" "$mode")" == "$CFG_WALL" ]] || return 1
    local key now; key="$(<"$C/key")"; now="$(cache_key "$mode")"
    # the picture is gone (deleted, its disk is not there): its colours are still these, only the line with its time and size is empty
    [[ -e "$(colour_source "$CFG_WALL")" ]] || now="$(sed "3s/.*/$(sed -n 3p <<<"$key")/" <<<"$now")"
    [[ "$key" == "$now" ]] || return 1
    while IFS=$'\t' read -r name out; do
        [[ -f "$C/tpl/$name" ]] || continue
        [[ -f "$out" && "$(<"$C/tpl/$name")" == "$(<"$out")" ]] && continue # unchanged: don't trigger reloads
        mkdir -p "${out%/*}"
        # atomic + durable (tmp, fsync, rename): a crash mid-write must never leave a NUL-padded file
        if command -v nexus-atomic-write >/dev/null; then nexus-atomic-write "$out" < "$C/tpl/$name"; else cp "$C/tpl/$name" "$out.tmp" && mv -f "$out.tmp" "$out"; fi
    done < <(list_templates)
    "$HOME/.local/bin/nexus-atomic-write" "$STATE_DIR/user/generated/material_colors.scss" < "$C/material_colors.scss"
    pre_process "$mode" # gsettings: libadwaita/GTK4 restyle live
    gtk3_now
    "$SCRIPT_DIR"/applycolor.sh 9>&- # kitty (SIGUSR1) + terminal sequences, backgrounded inside
    "$SCRIPT_DIR"/hypr_live_colors.sh 9>&- >/dev/null 2>&1 & # borders + title bars in the running Hyprland
    ( app_theme_for_mode "$mode" ) 9>&- >/dev/null 2>&1 &
    return 0
}

CUSTOM_DIR="$XDG_CONFIG_HOME/hypr/custom"
RESTORE_SCRIPT_DIR="$CUSTOM_DIR/scripts"
RESTORE_SCRIPT="$RESTORE_SCRIPT_DIR/__restore_video_wallpaper.sh"
THUMBNAIL_DIR="$RESTORE_SCRIPT_DIR/mpvpaper_thumbnails"
VIDEO_OPTS="no-audio loop hwdec=auto scale=bilinear interpolation=no video-sync=display-resample panscan=1.0 video-scale-x=1.0 video-scale-y=1.0 video-align-x=0.5 video-align-y=0.5 load-scripts=no"

is_video() {
    local extension="${1##*.}"; extension="${extension,,}" # a camera writes IMG_1.MOV
    [[ "$extension" == "mp4" || "$extension" == "webm" || "$extension" == "mkv" || "$extension" == "avi" || "$extension" == "mov" ]] && return 0 || return 1
}

kill_existing_mpvpaper() {
    pkill -9 '^mpvpaper' || true # by its own name: -f also hit an installation of it and whatever reads mpvpaper_thumbnails
}

create_restore_script() {
    local video_path=$1
    cat > "$RESTORE_SCRIPT.tmp" << EOF || { rm -f "$RESTORE_SCRIPT.tmp"; return 1; } # a full disk: not an empty one over the good one
#!/bin/bash
# Generated by switchwall.sh - Don't modify it by yourself.
# Time: $(date)

pkill -9 '^mpvpaper'

for monitor in \$(hyprctl monitors -j | jq -r '.[] | .name'); do
    mpvpaper -o "$VIDEO_OPTS" "\$monitor" $(printf %q "$video_path") &
    sleep 0.1
done
EOF
    mv "$RESTORE_SCRIPT.tmp" "$RESTORE_SCRIPT"
    chmod +x "$RESTORE_SCRIPT"
}

remove_restore() {
    cat > "$RESTORE_SCRIPT.tmp" << EOF
#!/bin/bash
# The content of this script will be generated by switchwall.sh - Don't modify it by yourself.
EOF
    mv "$RESTORE_SCRIPT.tmp" "$RESTORE_SCRIPT"
    chmod +x "$RESTORE_SCRIPT"  # Hyprland execs it at login
}

# through the running desktop: a file written here raced with a setting being saved at the same moment
set_option() { "$HOME/.local/bin/nexus-config-set" "$1" "$(jq -n --arg v "$2" '$v')"; }

# The newest wallpaper asked for. A run that is no longer it stops: its colours would only be replaced again.
WALL_LAST="$STATE_DIR/user/generated/.switchwall.newest"
WALL_RUN=""   # this run's mark; empty = it sets no wallpaper
WALL_ONLY=""  # it sets nothing else (no light/dark, type or colour that would be lost), so it may stop
WALL_SHOWN="" # already on the desktop
WALL_WAS=""   # the one before
WALL_PICKED="" # chosen in the file window: that moment counts, not the one the window was opened
WALL_FROM=""  # a run that keeps the wallpaper (light/dark, a palette): the one it started from
wallpaper_now() { jq -r '.background.wallpaperPath' "$SHELL_CONFIG_FILE" 2>/dev/null || echo ""; }
newest_wallpaper() { [[ -z "$WALL_RUN" || "$(cat "$WALL_LAST" 2>/dev/null)" == "$WALL_RUN" ]]; }
claim() { # FILE [WORD]: writes this run's mark there, unless a later click has one; fails then. Lock 8 is held
    # "<boot> <when this process was made> <pid>": clicks close together get here in any order, the last click counts
    local boot lb lt lp x st; read -r boot < /proc/sys/kernel/random/boot_id; read -r st < /proc/$$/stat; st=(${st##*) }); st=${WALL_PICKED:-${st[19]}}
    CLAIM="$boot $st $$"
    { read -r lb lt lp x < "$1"; } 2>/dev/null
    if [[ "$lb" == "$boot" && "$lt" =~ ^[0-9]+$ ]] && (( lt > st || (lt == st && lp > $$) )); then return 1; fi
    printf '%s' "$CLAIM${2:+ $2}" > "$1"
}
# Light or dark: the last click counts as well. The shell sends the mode of that moment with every picture; such a run is
# often overtaken by a light/dark click right after it, and put the old mode back
claim_mode() { WALL_PICKED="" claim "$WALL_LAST.mode" "$mode_flag"; }
newest_mode() { local b s p m; { read -r b s p m < "$WALL_LAST.mode"; } 2>/dev/null; [[ "$m" == dark || "$m" == light ]] && printf %s "$m" || printf %s "$mode_flag"; }
later_mode() { # light or dark, when that was clicked after this run was made
    local b s p m boot st; { read -r b s p m < "$WALL_LAST.mode"; } 2>/dev/null
    read -r boot < /proc/sys/kernel/random/boot_id; read -r st < /proc/$$/stat; st=(${st##*) })
    if [[ "$b" == "$boot" && "$s" =~ ^[0-9]+$ && ( "$m" == dark || "$m" == light ) ]] && (( s > st[19] || (s == st[19] && p > $$) )); then printf %s "$m"; fi
}
stop_if_old() { [[ -z "$WALL_ONLY" ]] || newest_wallpaper || exit 0; }
show_wallpaper_now() { # [variant]: the -dark/-light brother will be shown instead, so not this one now
    if is_video "$imgpath"; then
        command -v mpvpaper >/dev/null && command -v ffmpeg >/dev/null || return 0 # it may not come to anything
    fi
    { flock -w 10 8
      claim "$WALL_LAST" || { WALL_RUN="$CLAIM"; return 0; }
      WALL_RUN="$CLAIM"
      if [[ -z "${1:-}" ]] && ! is_video "$imgpath"; then set_wallpaper_path "$imgpath" 8>&-; WALL_SHOWN="$imgpath"; fi; } 8>"$WALL_LAST.lock"
}

set_wallpaper_path() {
    local path="$1"
    [[ "$path" != "$WALL_SHOWN" ]] && newest_wallpaper || return 0
    [[ -z "$WALL_FROM" || "$(wallpaper_now)" == "$WALL_FROM" ]] || return 0 # another one was chosen meanwhile
    if [ -f "$SHELL_CONFIG_FILE" ]; then
        set_option background.wallpaperPath "$path"
    fi
}

set_thumbnail_path() {
    local path="$1"
    if [ -f "$SHELL_CONFIG_FILE" ]; then
        set_option background.thumbnailPath "$path"
    fi
}

categorize_wallpaper() {
    img_cat=$("$SCRIPT_DIR/../ai/gemini-categorize-wallpaper.sh" "$1") || return # no answer: the category from before stays
    mkdir -p "$STATE_DIR/user/generated/wallpaper"
    echo "$img_cat" > "$STATE_DIR/user/generated/wallpaper/category.txt"
}

switch() {
    imgpath="$1"
    mode_flag="$2"
    type_flag="$3"
    color_flag="$4"
    color="$5"

    # Start Gemini auto-categorization if enabled; never while the AI features are off or local only
    aiStylingEnabled=$(jq -r '.background.widgets.clock.cookie.aiStyling and .policies.ai == 1' "$SHELL_CONFIG_FILE")
    # a colour/mode-only change (--noswitch, same wallpaper) does no wallpaper work at all
    local same_wall=""
    if [[ -n "$noswitch_flag" && "$imgpath" == "$(jq -r '.background.wallpaperPath' "$SHELL_CONFIG_FILE" 2>/dev/null)" ]]; then
        same_wall=1
    fi
    if [[ "$aiStylingEnabled" == "true" && -z "$same_wall" ]]; then
        categorize_wallpaper "$imgpath" 9>&- &
    fi

    matugen_args=(--source-color-index 0)

    if [[ "$color_flag" == "1" && -z "$PRESET_ACTIVE" ]]; then
        matugen_args+=(color hex "$color")
        generate_colors_material_args=(--color "$color")
    else
        if [[ -z "$imgpath" ]]; then
            echo 'Aborted'
            exit 0
        fi

        if [[ -n "$same_wall" ]]; then
            local src; src="$(colour_source "$imgpath")"
            if is_video "$imgpath" && [[ ! -f "$src" ]]; then
                mkdir -p "$THUMBNAIL_DIR"; ffmpeg -y -i "$imgpath" -vframes 1 -update 1 "$src" 2>/dev/null
            fi
            local last=""; [[ -r "$src" ]] || last="$(head -c 7 "$STATE_DIR/user/generated/color.txt" 2>/dev/null)"
            if [[ "$last" =~ ^#[A-Fa-f0-9]{6}$ ]]; then # the picture was deleted since: the colour that was taken from it is still known
                matugen_args+=(color hex "$last")
                generate_colors_material_args=(--color "$last")
            else
            matugen_args+=(image "$src")
            generate_colors_material_args=(--path "$src")
            fi
        else
        kill_existing_mpvpaper

        if is_video "$imgpath"; then
            mkdir -p "$THUMBNAIL_DIR"

            missing_deps=()
            if ! command -v mpvpaper &> /dev/null; then
                missing_deps+=("mpvpaper")
            fi
            if ! command -v ffmpeg &> /dev/null; then
                missing_deps+=("ffmpeg")
            fi
            if [ ${#missing_deps[@]} -gt 0 ]; then
                echo "Missing deps: ${missing_deps[*]}"
                missing=() by_yay=''
                for dep in "${missing_deps[@]}"; do
                    "$HOME/.local/bin/nexus-pkg" info "$dep" &>/dev/null || missing+=("$dep")
                done
                if [ ${#missing[@]} -gt 0 ] && command -v yay &>/dev/null; then by_yay=1; missing=(); fi # Arch: from the AUR
                if [ ${#missing[@]} -gt 0 ]; then
                    notify-send -a "Wallpaper switcher" -c "im.error" "Can't switch to video wallpaper" "It needs ${missing[*]}, which is not in the $("$HOME/.local/bin/nexus-pkg" source) archive."
                    exit 0
                fi
                flock -u 9 # the question may stay open for a while: let colour changes through
                action=$(notify-send \
                    -a "Wallpaper switcher" \
                    -c "im.error" \
                    -A "install_arch=Install" \
                    "Can't switch to video wallpaper" \
                    "It needs a program that is not installed: ${missing_deps[*]}")
                if [[ "$action" == "install_arch" ]]; then
                    if [ -n "$by_yay" ]; then kitty -1 yay -S "${missing_deps[@]}"
                    else "$HOME/.local/bin/nexus-pkg" gui-install "${missing_deps[@]}" >/dev/null 2>&1; fi
                    if command -v mpvpaper &>/dev/null && command -v ffmpeg &>/dev/null; then
                        notify-send "Video wallpapers work now" "Choose the video again." -a "Wallpaper switcher"
                    else
                        notify-send "It was not installed" "Nothing was changed." -a "Wallpaper switcher"
                    fi
                fi
                exit 0
            fi

            # Set wallpaper path
            set_wallpaper_path "$imgpath"

            # Set video wallpaper
            local video_path="$imgpath"
            monitors=$(hyprctl monitors -j | jq -r '.[] | .name')
            for monitor in $monitors; do
                mpvpaper -o "$VIDEO_OPTS" "$monitor" "$video_path" 9>&- &
                sleep 0.1
            done

            # Extract first frame for color generation
            thumbnail="$THUMBNAIL_DIR/$(basename "$imgpath").jpg"
            ffmpeg -y -i "$imgpath" -vframes 1 -update 1 "$thumbnail" 2>/dev/null # -update: "%20d" in the name is no number to fill in

            # Set thumbnail path
            set_thumbnail_path "$thumbnail"

            if [ -f "$thumbnail" ]; then
                matugen_args+=(image "$thumbnail")
                generate_colors_material_args=(--path "$thumbnail")
                create_restore_script "$video_path"
            else
                echo "Cannot take a picture from the video for the colors"
                remove_restore
                exit 1
            fi
        else
            local src; src="$(colour_source "$imgpath")"
            matugen_args+=(image "$src")
            generate_colors_material_args=(--path "$src")
            # Update wallpaper path in config
            set_wallpaper_path "$imgpath"
            remove_restore
        fi
        fi
    fi

    # Determine mode if not set
    if [[ -z "$mode_flag" ]]; then
        current_mode=$(gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null | tr -d "'")
        if [[ "$current_mode" == "prefer-dark" ]]; then
            mode_flag="dark"
        else
            mode_flag="light"
        fi
    fi

    # enforce dark mode for terminal
    if [[ -n "$mode_flag" ]]; then
        matugen_args+=(--mode "$mode_flag")
        if [[ $(jq -r '.appearance.wallpaperTheming.terminalGenerationProps.forceDarkMode' "$SHELL_CONFIG_FILE") == "true" ]]; then
            generate_colors_material_args+=(--mode "dark")
        else
            generate_colors_material_args+=(--mode "$mode_flag")
        fi
    fi
    [[ -n "$type_flag" ]] && matugen_args+=(--type "$type_flag") && generate_colors_material_args+=(--scheme "$type_flag")
    generate_colors_material_args+=(--termscheme "$terminalscheme" --blend_bg_fg)
    # no --cache here. color.txt is matugen's kde_colors template (source colour); generate_colors_material.py
    # wrote its OWN quantised colour over it on this path only, so the per-mode caches disagreed and a
    # dark -> light -> dark round trip swapped color.txt / tpl/kde_colors.

    if [[ -z "$PRESET_ACTIVE" && " ${matugen_args[*]} " == *" image "* && ! -r "${generate_colors_material_args[1]}" ]]; then
        notify-send -a "Wallpaper switcher" "Colours not changed" "The wallpaper picture can't be read: ${generate_colors_material_args[1]}"
        exit 1
    fi

    pre_process "$mode_flag"

    # Check if app and shell theming is enabled in config
    if [ -f "$SHELL_CONFIG_FILE" ]; then
        enable_apps_shell=$(jq -r '.appearance.wallpaperTheming.enableAppsAndShell' "$SHELL_CONFIG_FILE")
        if [ "$enable_apps_shell" == "false" ]; then
            echo "App and shell theming disabled, skipping matugen and color generation"
            gtk3_now # the mode still changes
            return
        fi
    fi

    # Set harmony and related properties
    if [ -f "$SHELL_CONFIG_FILE" ]; then
        harmony=$(jq -r '.appearance.wallpaperTheming.terminalGenerationProps.harmony' "$SHELL_CONFIG_FILE")
        harmonize_threshold=$(jq -r '.appearance.wallpaperTheming.terminalGenerationProps.harmonizeThreshold' "$SHELL_CONFIG_FILE")
        term_fg_boost=$(jq -r '.appearance.wallpaperTheming.terminalGenerationProps.termFgBoost' "$SHELL_CONFIG_FILE")
        [[ "$harmony" != "null" && -n "$harmony" ]] && generate_colors_material_args+=(--harmony "$harmony")
        [[ "$harmonize_threshold" != "null" && -n "$harmonize_threshold" ]] && generate_colors_material_args+=(--harmonize_threshold "$harmonize_threshold")
        [[ "$term_fg_boost" != "null" && -n "$term_fg_boost" ]] && generate_colors_material_args+=(--term_fg_boost "$term_fg_boost")
    fi

    stop_if_old
    invalidate_caches
    local failed="" # the step to tell the user about
    local generated=1 # "" = a step failed: these colours must not be cached as this mode's
    if [[ -n "$PRESET_ACTIVE" ]]; then
        read_config
        preset_generate "$mode_flag" "" "$STATE_DIR/user/generated/material_colors.scss" "$CFG_WALL" \
            || { echo "[switchwall] preset '$CFG_PRESET' failed" >&2; generated=""; failed=preset; }
        icons_now; gtk3_now
    else
    matugen "${matugen_args[@]}" || { generated=""; failed=matugen; }
    icons_now; gtk3_now
    local scss="$STATE_DIR/user/generated/material_colors.scss"
    if "$VENV_DIR/bin/python3" "$SCRIPT_DIR/generate_colors_material.py" "${generate_colors_material_args[@]}" > "$scss.tmp" && [[ -s "$scss.tmp" ]]; then
        mv "$scss.tmp" "$scss"
    else
        rm -f "$scss.tmp"; generated=""; failed=${failed:-terminal}
    fi
    fi
    # a damaged picture (half a download) cannot be drawn: the desktop would be black from the next start on. Colours that came
    # from the picture say that it is whole
    if [[ ( "$failed" == matugen || -n "$PRESET_ACTIVE" || "$color_flag" == 1 ) && -n "$WALL_RUN" && "$imgpath" != "$WALL_WAS" && -f "$WALL_WAS" ]] \
        && ! is_video "$imgpath" && command -v magick >/dev/null && ! magick "-[0]" null: < "$imgpath" 2>/dev/null; then
        set_wallpaper_path "$WALL_WAS"
        notify-send -a "Wallpaper switcher" -- "The wallpaper was not changed" "The picture is damaged: $imgpath"
    elif [[ -n "$failed" ]]; then
        local title="The colours were not changed" why="They could not be made from this picture. Try another one, or a ready-made palette."
        case $failed in
            preset) why="The palette could not be loaded. Choose another one in Settings > Theme & colours." ;;
            matugen) command -v matugen >/dev/null || why="The program that makes them, matugen, isn't installed." ;;
            terminal) title="The terminal kept its old colours" why="Everything else has the new ones." ;;
        esac
        "$HOME/.local/bin/nexus-do" --say "$title" "$why" 9>&-
    fi
    "$SCRIPT_DIR"/applycolor.sh 9>&-
    "$SCRIPT_DIR"/hypr_live_colors.sh 9>&- >/dev/null 2>&1 & # borders + title bars in the running Hyprland

    post_process

    # cache this mode's outputs and precompute the other mode in the background, so the next
    # light/dark toggle is a file copy. Skipped for a one-off explicit --type (not saved in the config).
    # only while the settings still ask for what these colours were made from: a newer choice is written before its run gets
    # its turn, and they would be kept as that one's
    [[ -n "$type_given" ]] || read_config
    if [[ -z "$type_given" && -n "$generated" ]] && newest_wallpaper && [[ -z "$imgpath" || "$CFG_WALL" == "$imgpath" ]]         && [[ "$CFG_TYPE|$CFG_ACCENT|$CFG_PRESET" == "$MADE_FOR" ]]; then
        save_cache "$mode_flag" "$(cache_key "$mode_flag")"
        local other=light; [[ "$mode_flag" == "light" ]] && other=dark
        ( renice -n 19 -p "$BASHPID" >/dev/null 2>&1; ionice -c 3 -p "$BASHPID" >/dev/null 2>&1; sleep 8; precompute_mode "$other" "$type_flag" "$color_flag" "$color" ) 9>&- >/dev/null 2>&1 &
    fi
}

main() {
    imgpath=""
    mode_flag=""
    type_flag=""
    color_flag=""
    color=""
    noswitch_flag=""
    type_given=""
    color_given=""
    image_given=""

    get_type_from_config() {
        jq -r '.appearance.palette.type' "$SHELL_CONFIG_FILE" 2>/dev/null || echo "auto"
    }
    get_accent_color_from_config() {
        jq -r '.appearance.palette.accentColor' "$SHELL_CONFIG_FILE" 2>/dev/null || echo ""
    }
    # where colours come from: auto (wallpaper), accent (accentColor), preset (palette.preset)
    set_palette_source() { # auto | accent COLOR | preset ID ; the new value first, the old one cleared last: Settings never
                           # shows "from your wallpaper" in between
        local K=appearance.palette v; v=$(jq -n --arg v "${2-}" '$v')
        case $1 in
            accent) set -- $K.accentColor "$v" $K.source '"accent"' $K.preset '""' ;;
            preset) set -- $K.preset "$v" $K.source '"preset"' $K.accentColor '""' ;;
            *) set -- $K.source '"auto"' $K.accentColor '""' $K.preset '""' ;;
        esac
        "$HOME/.local/bin/nexus-config-set" "$@"
    }
    get_palette_source() {
        jq -r '.appearance.palette.source // "auto"' "$SHELL_CONFIG_FILE" 2>/dev/null || echo auto
    }

    detect_scheme_type_from_image() {
        local img="$1"
        "$VENV_DIR/bin/python3" "$SCRIPT_DIR"/scheme_for_image.py "$img" 2>/dev/null | tr -d '\n'
    }

    while [[ $# -gt 0 ]]; do
        case "$1" in
            --mode)
                mode_flag="$2"
                shift 2 || exit 2
                ;;
            --type)
                type_given=1
                type_flag="$2"
                shift 2 || exit 2
                ;;
            --color)
                color_given=1
                if [[ "$2" =~ ^#?[A-Fa-f0-9]{6}$ ]]; then
                    set_palette_source accent "$2"
                    shift 2
                elif [[ "$2" == "clear" ]]; then
                    set_palette_source auto
                    shift 2
                else
                    command -v hyprpicker >/dev/null || notify-send -a NexusOS "No colour was picked" "The program for it, hyprpicker, isn't installed."
                    picked="$(hyprpicker --no-fancy)"
                    if [[ "$picked" =~ ^#?[A-Fa-f0-9]{6}$ ]]; then
                        set_palette_source accent "$picked"
                    fi
                    shift
                fi
                ;;
            --preset) # NexusOS colour preset id (scripts/colors/presets.json)
                color_given=1
                if python3 "$SCRIPT_DIR/preset_theme.py" list | grep -qx -- "$2"; then
                    set_palette_source preset "$2"
                else
                    echo "[switchwall] unknown preset '$2'" >&2
                fi
                shift 2 || exit 2
                ;;
            --auto) # colours from the wallpaper again
                color_given=1
                set_palette_source auto
                shift
                ;;
            --image)
                image_given=1
                imgpath="$2"
                shift 2 || exit 2
                ;;
            --noswitch)
                noswitch_flag="1"
                imgpath=$(jq -r '.background.wallpaperPath' "$SHELL_CONFIG_FILE" 2>/dev/null || echo "")
                shift
                ;;
            *)
                if [[ -z "$imgpath" ]]; then
                    imgpath="$1"
                    image_given=1
                fi
                shift
                ;;
        esac
    done

    # ask for the wallpaper BEFORE taking the lock. The picker waits on the user, and while it held
    # the lock every light/dark toggle and palette change queued behind it (then ran unlocked after 60 s).
    # Cancel = no change.
    if [[ -z "$imgpath" && -z "$color_given" && -z "$noswitch_flag" ]]; then
        cd "$(xdg-user-dir PICTURES)/Wallpapers/showcase" 2>/dev/null || cd "$(xdg-user-dir PICTURES)/Wallpapers" 2>/dev/null || cd "$(xdg-user-dir PICTURES)" || exit 1
        imgpath="$($HOME/.local/bin/nexus-pick-image 'Choose wallpaper' "$PWD")"
        [[ -n "$imgpath" && -f "$imgpath" ]] || exit 0
        image_given=1
        read -r WALL_PICKED _ < /proc/uptime; WALL_PICKED=${WALL_PICKED/./} # hundredths of a second, as in /proc/PID/stat
    fi

    # a picture that is gone, or whose name the settings cannot hold (not UTF-8), would leave the desktop without a wallpaper
    if [[ -n "$image_given" && -n "$imgpath" ]]; then
        local why="" mime
        if [[ ! -f "$imgpath" || ! -r "$imgpath" ]]; then why="The picture can't be read: $imgpath"
        elif ! is_video "$imgpath" && [[ "${imgpath,,}" != *.svg ]] && mime="$(file -Lb --mime-type -- "$imgpath")" && [[ "$mime" != image/* ]]; then why="It is not a picture, or it is empty: $imgpath"
        elif [[ "${mime:-}" == image/avif ]] && ! compgen -G "/usr/lib*/qt6/plugins/imageformats/*avif*" >/dev/null && ! compgen -G "/usr/lib/*/qt6/plugins/imageformats/*avif*" >/dev/null; then # Qt alone cannot draw it: a black desktop
            why="AVIF pictures need the package $(command -v pacman >/dev/null && echo kimageformats || echo kimageformat6-plugins). Install it, or save the picture as JPEG or PNG."
        elif [[ "${mime:-}" == image/png ]] && ! tail -c 65536 -- "$imgpath" | grep -aq IEND && command -v magick >/dev/null && ! magick "-[0]" null: < "$imgpath" 2>/dev/null; then why="The picture is damaged: $imgpath" # half a download
        elif [[ "$(jq -nr --arg v "$imgpath" '$v')" != "$imgpath" ]]; then why="The name of the file has letters that can't be used here. Give it another name first."; fi
        [[ -z "$why" ]] || { notify-send -a "Wallpaper switcher" -- "The wallpaper was not changed" "$why"; exit 1; }
    fi

    # one run at a time (repeated clicks queue up; the last one wins)
    mkdir -p "$STATE_DIR/user/generated"
    if [[ "$mode_flag" == dark || "$mode_flag" == light ]]; then
        { flock -w 10 8; claim_mode || true; } 8>"$WALL_LAST.lock"
        mode_flag="$(newest_mode)"
    fi
    # a wallpaper is shown at once, the colours follow when this run gets its turn
    WALL_WAS="$(wallpaper_now)"
    if [[ -n "$image_given" && -z "$noswitch_flag" && -f "$imgpath" && -r "$imgpath" ]]; then
        local brother=""; [[ -z "$mode_flag" || "$(resolve_mode_image "$imgpath" "$mode_flag")" == "$imgpath" ]] || brother=1
        show_wallpaper_now $brother
        [[ -n "$type_given$color_given$brother" ]] || [[ -n "$mode_flag"             && "$(gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null)" != "'prefer-$mode_flag'" ]] || WALL_ONLY=1
    fi
    exec 9>"$LOCK_FILE"
    flock -w 60 9
    stop_if_old
    [[ -z "$mode_flag" ]] || mode_flag="$(newest_mode)"
    # a newer picture, but this run also asks for light/dark, a type or a colour: that, with the newer picture
    if ! newest_wallpaper; then noswitch_flag=1; WALL_RUN=""; fi
    # not the one from before the wait: it put the old wallpaper back over one chosen just before
    if [[ -n "$noswitch_flag" ]]; then imgpath="$(wallpaper_now)"; WALL_FROM="$imgpath"; fi

    # NexusOS fast path: light/dark toggle with both palettes cached
    if [[ -n "$noswitch_flag" && ( "$mode_flag" == "dark" || "$mode_flag" == "light" ) \
          && -z "$type_given" && -z "$color_given" && -z "$image_given" ]]; then
        read_config
        if fast_mode_switch "$mode_flag"; then
            exit 0
        fi
    fi

    # a colour preset is active (only "auto" follows the wallpaper)
    palette_source="$(get_palette_source)"
    PRESET_ACTIVE=""
    if [[ "$palette_source" == "preset" ]]; then
        read_config
        [[ -n "$CFG_PRESET" ]] && PRESET_ACTIVE=1
    fi

    # If accentColor is set in config, use it
    config_color="$(get_accent_color_from_config)"
    if [[ "$config_color" =~ ^#?[A-Fa-f0-9]{6}$ ]]; then
        color_flag="1"
        color="$config_color"
    fi

    # If type_flag is not set, get it from config
    if [[ -z "$type_flag" ]]; then
        type_flag="$(get_type_from_config)"
    fi

    # Validate type_flag (allow 'auto' as well)
    allowed_types=(scheme-content scheme-expressive scheme-fidelity scheme-fruit-salad scheme-monochrome scheme-neutral scheme-rainbow scheme-tonal-spot auto)
    valid_type=0
    for t in "${allowed_types[@]}"; do
        if [[ "$type_flag" == "$t" ]]; then
            valid_type=1
            break
        fi
    done
    if [[ $valid_type -eq 0 ]]; then
        echo "[switchwall.sh] Warning: Invalid type '$type_flag', defaulting to 'auto'" >&2
        type_flag="auto"
    fi

    # Only prompt for wallpaper if not using --color and not using --noswitch and no imgpath set
    if [[ -z "$imgpath" && -z "$color_flag" && -z "$noswitch_flag" ]]; then
        cd "$(xdg-user-dir PICTURES)/Wallpapers/showcase" 2>/dev/null || cd "$(xdg-user-dir PICTURES)/Wallpapers" 2>/dev/null || cd "$(xdg-user-dir PICTURES)" || return 1
        imgpath="$($HOME/.local/bin/nexus-pick-image 'Choose wallpaper' "$PWD")"
    fi

    # a new wallpaper drops the accent colour, unless the user chose a custom accent / preset on purpose
    if [[ -n "$imgpath" && -z "$noswitch_flag" && "$palette_source" != "accent" && "$palette_source" != "preset" ]]; then
        # nothing to drop: then it is not written, or an accent clicked at this moment (the first login) would be lost
        [[ "$palette_source" == auto && ( -z "$config_color" || "$config_color" == null ) ]] || set_palette_source auto
        color_flag=""
        color=""
    fi

    read_config; MADE_FOR="$CFG_TYPE|$CFG_ACCENT|$CFG_PRESET"
    # If type_flag is 'auto', detect scheme type from image (after imgpath is set)
    if [[ "$type_flag" == "auto" && -n "$PRESET_ACTIVE" ]]; then
        type_flag="scheme-tonal-spot" # unused by presets: skip the image analysis
    elif [[ "$type_flag" == "auto" ]]; then
        if [[ -n "$imgpath" && -f "$imgpath" ]]; then
            detected_type="$(detect_scheme_type_from_image "$(is_video "$imgpath" && echo "$imgpath" || colour_source "$imgpath")")"
            stop_if_old # nothing is written yet
            # Only use detected_type if it's valid
            valid_detected=0
            for t in "${allowed_types[@]}"; do
                if [[ "$detected_type" == "$t" && "$detected_type" != "auto" ]]; then
                    valid_detected=1
                    break
                fi
            done
            if [[ $valid_detected -eq 1 ]]; then
                type_flag="$detected_type"
            else
                echo "[switchwall] Warning: Could not auto-detect a valid scheme, defaulting to 'scheme-tonal-spot'" >&2
                type_flag="scheme-tonal-spot"
            fi
        else
            echo "[switchwall] Warning: No image to auto-detect scheme from, defaulting to 'scheme-tonal-spot'" >&2
            type_flag="scheme-tonal-spot"
        fi
    fi

    # clicked while the picture was looked at: taken over now, or the apps get the old mode first and the right one 3 s later
    local later; later="$(later_mode)"; [[ -z "$later" ]] || mode_flag="$later"
    # If mode_flag is dark or light, try to find a variant with that mode suffix
    if [[ "$mode_flag" == "dark" || "$mode_flag" == "light" ]]; then
        # Get directory, filename without extension, and extension
        local imgdir="$(dirname "$imgpath")"
        local imgbase="$(basename "$imgpath")"
        local imgname="${imgbase%.*}"
        local imgext="${imgbase##*.}"

        # Strip existing -dark or -light suffix
        local stripped_name="${imgname%-dark}"
        stripped_name="${stripped_name%-light}"

        # Construct the new path with the requested mode suffix
        local new_imgpath="${imgdir}/${stripped_name}-${mode_flag}.${imgext}"
        local new_stripped_imgpath="${imgdir}/${stripped_name}.${imgext}"

        # If the variant exists, use it
        if [[ -f "$new_imgpath" ]]; then
            imgpath="$new_imgpath"
        elif [[ -f "$new_stripped_imgpath" ]]; then
            imgpath="$new_stripped_imgpath"
        fi
    fi

    switch "$imgpath" "$mode_flag" "$type_flag" "$color_flag" "$color"
}

main "$@"
