#!/usr/bin/env bash
# only for the Material Code extension; without it this just added an unknown key to settings.json.
# The palette reaches VS Code through ~/.config/nexusos/theme/nexus-vscode.py.
compgen -G "$HOME/.*/extensions/*material-code*" >/dev/null || exit 0
COLOR_FILE_PATH="${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/user/generated/color.txt"

# Define an array of possible VSCode settings file paths for various forks
settings_paths=(
    "${XDG_CONFIG_HOME:-$HOME/.config}/Code/User/settings.json"
    "${XDG_CONFIG_HOME:-$HOME/.config}/VSCodium/User/settings.json"
    "${XDG_CONFIG_HOME:-$HOME/.config}/Code - OSS/User/settings.json"
    "${XDG_CONFIG_HOME:-$HOME/.config}/Code - Insiders/User/settings.json"
    "${XDG_CONFIG_HOME:-$HOME/.config}/Cursor/User/settings.json"
    "${XDG_CONFIG_HOME:-$HOME/.config}/Antigravity/User/settings.json"
    "${XDG_CONFIG_HOME:-$HOME/.config}/Windsurf/User/settings.json"
    
    # Add more paths as needed for other forks
)

new_color=$(cat "$COLOR_FILE_PATH")
[[ -n "$new_color" ]] || exit 0

# Loop through each settings file path
for CODE_SETTINGS_PATH in "${settings_paths[@]}"; do
    if [[ -f "$CODE_SETTINGS_PATH" ]]; then
        # Try to update the key if it exists
        if grep -q '"material-code.primaryColor"' "$CODE_SETTINGS_PATH"; then
            sed -i --follow-symlinks -E \
                "s/(\"material-code.primaryColor\"\s*:\s*\")[^\"]*(\")/\1${new_color}\2/" \
                "$CODE_SETTINGS_PATH"
        else # If the key is not already there, add it
            # at the start: the end can be "{}", have a comma already or a comment after it
            sed -i --follow-symlinks -z -E 's/^(\s*\{)\s*\}/\1\n  "material-code.primaryColor": "'"$new_color"'"\n}/; t; s/^(([ \t]*\/\/[^\n]*\n|\/\*([^*]|\*+[^*\/])*\*+\/|\s)*\{)/\1\n  "material-code.primaryColor": "'"$new_color"'",/' "$CODE_SETTINGS_PATH"
        fi
    fi
done

