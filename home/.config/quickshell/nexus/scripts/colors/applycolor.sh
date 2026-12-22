#!/usr/bin/env bash

QUICKSHELL_CONFIG_NAME="nexus"
XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
CONFIG_DIR="$XDG_CONFIG_HOME/quickshell/$QUICKSHELL_CONFIG_NAME"
CACHE_DIR="$XDG_CACHE_HOME/quickshell"
STATE_DIR="$XDG_STATE_HOME/quickshell"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

term_alpha=100 #Set this to < 100 make all your terminals transparent
if [ ! -d "$STATE_DIR"/user/generated ]; then
  mkdir -p "$STATE_DIR"/user/generated
fi
cd "$CONFIG_DIR" || exit

colornames=''
colorstrings=''
colorlist=()
colorvalues=()

colornames=$(cat $STATE_DIR/user/generated/material_colors.scss | cut -d: -f1)
colorstrings=$(cat $STATE_DIR/user/generated/material_colors.scss | cut -d: -f2 | cut -d ' ' -f2 | cut -d ";" -f1)
IFS=$'\n'
colorlist=($colornames)     # Array of color names
colorvalues=($colorstrings) # Array of color values

# NexusOS: all substitutions in one sed script (was one sed process per colour per file)
SEDSCRIPT="$STATE_DIR/user/generated/terminal/.colors.sed"
mkdir -p "$STATE_DIR"/user/generated/terminal
for i in "${!colorlist[@]}"; do
  printf 's/%s #/%s/g\n' "${colorlist[$i]}" "${colorvalues[$i]#\#}"
done > "$SEDSCRIPT"

apply_kitty() {  
  # Check if terminal escape sequence template exists
  if [ ! -f "$SCRIPT_DIR/terminal/kitty-theme.conf" ]; then
    echo "Template file not found for Kitty theme. Skipping that."
    return
  fi
  # NexusOS: build in a temp file, then replace atomically (tmp + fsync + rename; never a NUL-padded theme after a crash)
  mkdir -p "$STATE_DIR"/user/generated/terminal
  local KT="$STATE_DIR"/user/generated/terminal/kitty-theme.conf KTMP
  KTMP=$(mktemp "$STATE_DIR/user/generated/terminal/.kitty-theme.XXXXXX")
  cp "$SCRIPT_DIR/terminal/kitty-theme.conf" "$KTMP"
  # Apply colors
  sed -i -f "$SEDSCRIPT" "$KTMP"
  # NexusOS: kitty surface = Settings window surface (material background), flat tabs in Settings' tonal roles,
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
  if command -v nexus-atomic-write >/dev/null; then nexus-atomic-write "$KT" < "$KTMP" && rm -f "$KTMP"; else chmod 644 "$KTMP"; mv -f "$KTMP" "$KT"; fi

  # Reload
  if ! pgrep -f kitty >/dev/null; then
    return
  fi
  pkill -USR1 -x kitty || true # C25: one signal to every kitty, no word-split pid list
}

apply_anyterm() {
  # Check if terminal escape sequence template exists
  if [ ! -f "$SCRIPT_DIR/terminal/sequences.txt" ]; then
    echo "Template file not found for Terminal. Skipping that."
    return
  fi
  # Copy template
  mkdir -p "$STATE_DIR"/user/generated/terminal
  cp "$SCRIPT_DIR/terminal/sequences.txt" "$STATE_DIR"/user/generated/terminal/sequences.txt
  # Apply colors
  sed -i -f "$SEDSCRIPT" "$STATE_DIR"/user/generated/terminal/sequences.txt

  sed -i "s/\$alpha/$term_alpha/g" "$STATE_DIR/user/generated/terminal/sequences.txt"

  for file in /dev/pts/*; do
    if [[ $file =~ ^/dev/pts/[0-9]+$ ]]; then
      {
      cat "$STATE_DIR"/user/generated/terminal/sequences.txt >"$file"
      } & disown || true
    fi
  done
}

apply_term() {
  apply_anyterm &
  apply_kitty &
}

# Check if terminal theming is enabled in config
CONFIG_FILE="$XDG_CONFIG_HOME/nexusos/config.json"
if [ -f "$CONFIG_FILE" ]; then
  enable_terminal=$(jq -r '.appearance.wallpaperTheming.enableTerminal' "$CONFIG_FILE")
  if [ "$enable_terminal" = "true" ]; then
    apply_term &
  fi
else
  echo "Config file not found at $CONFIG_FILE. Applying terminal theming by default."
  apply_term &
fi

# apply_qt & # Qt theming is already handled by kde-material-colors

# NexusOS: btop follows the palette (~/.config/btop/themes/nexus.theme, reloaded with SIGUSR2; no-op when unchanged)
python3 "$XDG_CONFIG_HOME/nexusos/theme/nexus-btop.py" >/dev/null 2>&1 &
