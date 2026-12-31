#!/usr/bin/env bash

if [[ -z "$1" ]]; then
    echo "Usage: $0 <target_locale> [model]"
    exit 1
fi

[ "$(jq -r '.policies.ai' "${XDG_CONFIG_HOME:-$HOME/.config}/nexusos/config.json" 2>/dev/null)" = 1 ] || { echo "Online AI is not allowed in Settings, Advanced" >&2; exit 1; }

# Variables
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
SHELL_CONFIG_DIR="$XDG_CONFIG_HOME/nexusos"
SHELL_CONFIG_FILE="${SHELL_CONFIG_DIR}/config.json"
TRANSLATIONS_DIR="${SCRIPT_DIR}/../../translations"
TRANSLATIONS_TARGET_DIR="${SHELL_CONFIG_DIR}/translations"
SOURCE_LOCALE="en_US"
NOTIFICATION_APP_NAME="Shell"
TARGET_LOCALE="$1"
MODEL="${2:-${GEMINI_MODEL:-gemini-2.5-flash}}"

# Update the source keys for translation
"${TRANSLATIONS_DIR}/tools/manage-translations.sh" update -l "$SOURCE_LOCALE" --yes
mkdir -p "$TRANSLATIONS_TARGET_DIR"

# Construct the prompt string
instruction='You are to translate the user interface of a **desktop shell**. Given a JSON object of key-value pairs, return a JSON with the same structure, with keys unchanged and values translated to '"$TARGET_LOCALE"'. Be as **concise** as possible to save screen space, and make sure terminology is relevant (e.g. "discharging" refers to the battery status).'

# Prepare request data using jq. The texts are read from the file: they are longer than one argument may be (128 KiB)
payload=$(jq -n \
    --arg instruction "$instruction" \
    --rawfile content "${TRANSLATIONS_DIR}/en_US.json" \
    --arg temperature "0" \
    --arg model "$MODEL" \
    '{
        contents: [{
            parts: [
                {text: ($instruction + "\n```\n" + $content + "\n```\n")}
            ]
        }],
        generationConfig: {
            temperature: ($temperature | tonumber),
            "responseMimeType": "application/json",
        }
    }'
) || { notify-send "Translation not started" "The texts could not be read." -a "$NOTIFICATION_APP_NAME"; exit 1; }

# Get API key
API_KEY=$(secret-tool lookup 'application' 'nexusos' | jq -r '.apiKeys.gemini')

if [[ -z "$API_KEY" || "$API_KEY" == null ]]; then
    notify-send "Translation not started" "It needs a Gemini API key: add it in the AI chat." -a "$NOTIFICATION_APP_NAME"
    exit 1
fi

# Notify start
notify-send "Translation started" "This takes about 2 minutes. You get a message when it is done." -a "$NOTIFICATION_APP_NAME"

# Make the request
response=$(curl --connect-timeout 10 --max-time 900 "https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent" \
-H @<(printf 'x-goog-api-key: %s\n' "$API_KEY") \
-H 'Content-Type: application/json' \
-X POST \
--data-binary @- <<< "$payload" 2> /dev/null)

# Write the result
target="${TRANSLATIONS_TARGET_DIR}/${TARGET_LOCALE}.json"
if ! jq -r '.candidates[0].content.parts[0].text // empty' <<<"$response" > "$target.tmp" || ! jq -e 'type == "object"' "$target.tmp" >/dev/null 2>&1; then
    rm -f "$target.tmp"
    notify-send "Translation failed" "No usable answer came back. Check the connection and the API key." -a "$NOTIFICATION_APP_NAME"
    exit 1
fi
mv "$target.tmp" "$target"
"$HOME/.local/bin/nexus-config-set" language.ui "$(jq -n --arg v "$TARGET_LOCALE" '$v')"
notify-send "Translation complete" "To refine it, edit ${TRANSLATIONS_TARGET_DIR}/${TARGET_LOCALE}.json" -a "$NOTIFICATION_APP_NAME"
