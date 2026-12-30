#!/bin/bash

INTERVAL=2
TOTAL_DURATION=30
SOURCE_TYPE="monitor"  # monitor | input
FIFO=$(mktemp -u "${XDG_RUNTIME_DIR:-/tmp}/songrec_out_XXXXXX")

while getopts "i:t:s:" opt; do
  case $opt in
    i) INTERVAL=$OPTARG ;;
    t) TOTAL_DURATION=$OPTARG ;;
    s) SOURCE_TYPE=$OPTARG ;;
    *) exit 1 ;;
  esac
done

if ! command -v songrec >/dev/null 2>&1; then
    exit 1
fi

if [ "$SOURCE_TYPE" = "monitor" ]; then
    sink=$(pactl get-default-sink)
    AUDIO_DEVICE=${sink:+$sink.monitor}
elif [ "$SOURCE_TYPE" = "input" ]; then
    AUDIO_DEVICE=$(pactl get-default-source) # "pactl info" says it in the language of the system
else
    echo "Invalid source type"
    exit 1
fi

if [ -z "$AUDIO_DEVICE" ] || ! pactl list short sources | cut -f2 | grep -xF -- "$AUDIO_DEVICE" >/dev/null; then
    exit 2 # nothing to listen to
fi

mkfifo "$FIFO"

cleanup() {
    kill "$SONGREC_PID" 2>/dev/null || true
    wait "$SONGREC_PID" 2>/dev/null
    rm -f "$FIFO"
}
trap cleanup EXIT

# timeout ends it: a separate "sleep, then kill" went on for the full time after a match
timeout "$TOTAL_DURATION" songrec listen --audio-device "$AUDIO_DEVICE" --request-interval "$INTERVAL" --json --disable-mpris > "$FIFO" &
SONGREC_PID=$!

while IFS= read -r line; do
    if echo "$line" | grep -q '"matches": \['; then
        echo "$line"
        exit 0
    fi
done < "$FIFO"

wait "$SONGREC_PID"
case $? in
    0|124) exit 0 ;; # listened to the end and found nothing
    *) exit 3 ;;
esac
