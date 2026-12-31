#!/usr/bin/env bash

if [[ -z "$1" ]]; then
    echo "Usage: $0 <image_path> [model] [prompt]"
    echo "Tip: set GEMINI_WALLPAPER_MODEL and/or GEMINI_WALLPAPER_PROMPT to provide defaults."
    exit 1
fi

[ "$(jq -r '.policies.ai' "${XDG_CONFIG_HOME:-$HOME/.config}/nexusos/config.json" 2>/dev/null)" = 1 ] || { echo "Online AI is not allowed in Settings, Advanced" >&2; exit 1; }

# Variables
SOURCE_IMG_PATH="$1"
MODEL="${2:-${GEMINI_WALLPAPER_MODEL:-gemini-2.5-flash}}" # We use the flash variant so it's fast
WALLPAPER_NAME="$(basename "$SOURCE_IMG_PATH" | tr -d '"\\')"
PROMPT="${3:-${GEMINI_WALLPAPER_PROMPT:-Categorize the wallpaper. Its file name is $WALLPAPER_NAME}}"
RESIZED_IMG_PATH=$(mktemp --suffix=.jpg) || exit 1
trap 'rm -f "$RESIZED_IMG_PATH"' EXIT

# Resize image for speed; of an animation the first picture. By its input: "%20d" in a name with [0] is a number for magick
magick "-[0]" -resize 200x -quality 50 "$RESIZED_IMG_PATH" < "$SOURCE_IMG_PATH"

# Get API key
API_KEY=$(secret-tool lookup 'application' 'nexusos' | jq -r '.apiKeys.gemini')

# Encode image to base64
if [[ "$(base64 --version 2>&1)" = *"FreeBSD"* ]]; then
    B64FLAGS="--input"
else
    B64FLAGS="-w0"
fi
B64DATA="$(base64 $B64FLAGS "$RESIZED_IMG_PATH")"

# Prepare request data
payload='{
    "contents": [{
        "parts":[
            {
                "inline_data": {
                "mime_type":"image/jpeg",
                "data": "'"$B64DATA"'"
                }
            },
            {"text": '"$(jq -n --arg t "$PROMPT" '$t')"'}
        ]
    }],
    "generationConfig": {
        "responseMimeType": "text/x.enum",
        "responseSchema": {
            "type": "string",
            "enum": [ "abstract", "anime", "city", "minimalist", "landscape", "plants", "person", "space" ]
        },
        "temperature": 0
    }
}'

# Make the request
response=$(curl --connect-timeout 10 --max-time 90 "https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent" \
-H @<(printf 'x-goog-api-key: %s\n' "$API_KEY") \
-H 'Content-Type: application/json' \
-X POST \
--data-binary @- <<< "$payload" 2> /dev/null)

# Write the result
printf '%s\n' "$response" | jq -er '.candidates[0].content.parts[0].text // empty' # no answer: not the word "null"
