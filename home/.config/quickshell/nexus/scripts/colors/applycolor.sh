#!/usr/bin/env bash

QUICKSHELL_CONFIG_NAME="nexus"
XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
CONFIG_DIR="$XDG_CONFIG_HOME/quickshell/$QUICKSHELL_CONFIG_NAME"
CACHE_DIR="$XDG_CACHE_HOME/quickshell"
STATE_DIR="$XDG_STATE_HOME/quickshell"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

term_alpha=100 # Below 100 makes all terminals transparent
if [ ! -d "$STATE_DIR"/user/generated ]; then
  mkdir -p "$STATE_DIR"/user/generated
fi
cd "$CONFIG_DIR" || exit

colornames=''
colorstrings=''
colorlist=()
colorvalues=()

colornames=$(cut -d: -f1 "$STATE_DIR/user/generated/material_colors.scss")
colorstrings=$(cut -d: -f2 "$STATE_DIR/user/generated/material_colors.scss" | cut -d ' ' -f2 | cut -d ";" -f1)
IFS=$'\n'
colorlist=($colornames)     # Array of color names
colorvalues=($colorstrings) # Array of color values

# all substitutions in one sed script
mkdir -p "$STATE_DIR"/user/generated/terminal
SEDSCRIPT=$(for i in "${!colorlist[@]}"; do
  printf 's/%s #/%s/g\n' "${colorlist[$i]}" "${colorvalues[$i]#\#}"
done)

keep() { # TEMP FILE: becomes FILE in one step, never a cut one after a crash or on a full disk
  if command -v nexus-atomic-write >/dev/null; then nexus-atomic-write "$2" < "$1" && rm -f "$1"; else chmod 644 "$1"; mv -f "$1" "$2"; fi
}

apply_kitty() {  
  # Check if terminal escape sequence template exists
  if [ ! -f "$SCRIPT_DIR/terminal/kitty-theme.conf" ]; then
    echo "Template file not found for Kitty theme. Skipping that."
    return
  fi
  mkdir -p "$STATE_DIR"/user/generated/terminal
  local KT="$STATE_DIR"/user/generated/terminal/kitty-theme.conf KTMP
  KTMP=$(mktemp "$STATE_DIR/user/generated/terminal/.kitty-theme.XXXXXX") || return
  sed -f <(echo "$SEDSCRIPT") "$SCRIPT_DIR/terminal/kitty-theme.conf" > "$KTMP" || { rm -f "$KTMP"; return; }
  # kitty surface = Settings window surface (material background), flat tabs in Settings' tonal roles,
  # opaque (no glass, DESIGN.md "Windows": the hyprbars bar and the terminal are one surface)
  python3 - "$KTMP" "$STATE_DIR"/user/generated/colors.json <<'PYK' || true
import json, re, sys
p, cj = sys.argv[1], sys.argv[2]
c = json.load(open(cj))
t = open(p).read()
t = re.sub(r"(?m)^background\s+.*$", "background            " + c["background"], t)
t = re.sub(r"(?m)^(active_tab_|inactive_tab_|tab_bar_background|#?\s*background_opacity).*\n", "", t)
t += ("\nactive_tab_foreground   %s\nactive_tab_background   %s\ninactive_tab_foreground %s\ninactive_tab_background %s\ntab_bar_background      %s\n"
      % (c["on_secondary_container"], c["secondary_container"], c["on_surface_variant"], c["background"], c["background"]))
t += "background_opacity      1.0\n"
open(p, "w").write(t)
PYK
  [ -s "$KTMP" ] && keep "$KTMP" "$KT" || { rm -f "$KTMP"; return; } # empty: the disk is full

  # Reload
  if ! pgrep -f kitty >/dev/null; then
    return
  fi
  pkill -USR1 -x kitty || true # one signal to every kitty, no word-split pid list
}

apply_anyterm() {
  # Check if terminal escape sequence template exists
  if [ ! -f "$SCRIPT_DIR/terminal/sequences.txt" ]; then
    echo "Template file not found for Terminal. Skipping that."
    return
  fi
  local ATMP
  ATMP=$(mktemp "$STATE_DIR/user/generated/terminal/.sequences.XXXXXX") || return
  sed -f <(echo "$SEDSCRIPT") -e "s/\$alpha/$term_alpha/g" "$SCRIPT_DIR/terminal/sequences.txt" > "$ATMP" &&
    keep "$ATMP" "$STATE_DIR/user/generated/terminal/sequences.txt" || { rm -f "$ATMP"; return; }

  for file in /dev/pts/*; do
    if [[ $file =~ ^/dev/pts/[0-9]+$ ]]; then
      {
      timeout 5 cat "$STATE_DIR"/user/generated/terminal/sequences.txt >"$file" # a terminal stopped with Ctrl+S takes nothing
      } & disown || true
    fi
  done
}

apply_term() {
  [ -n "$colornames" ] || return # no colours: the present ones stay
  apply_anyterm &
  apply_kitty &
}

# Check if terminal theming is enabled in config
CONFIG_FILE="$XDG_CONFIG_HOME/nexusos/config.json"
if [ -f "$CONFIG_FILE" ]; then
  enable_terminal=$(jq -r '.appearance.wallpaperTheming.enableTerminal' "$CONFIG_FILE")
  if [ "$enable_terminal" != "false" ]; then # not in the file: on, as in Settings
    apply_term &
  fi
else
  echo "Config file not found at $CONFIG_FILE. Applying terminal theming by default."
  apply_term &
fi

# Qt colours come from nexus-qt.py (see switchwall.sh)

# btop follows the palette (~/.config/btop/themes/nexus.theme, reloaded with SIGUSR2; no-op when unchanged)
python3 "$XDG_CONFIG_HOME/nexusos/theme/nexus-btop.py" >/dev/null 2>&1 &
