#!/usr/bin/env bash
# Screen recording with wf-recorder. Running it again while a recording runs stops it.
#   record.sh [--fullscreen [--output NAME]] [--sound] [--voice] [--region "X,Y WxH"]
#   record.sh --stop    only stops
#   record.sh --check   clears the sign in the bar when the recorder is gone
# adapted from Omarchy bin/omarchy-capture-screenrecording (MIT, basecamp/omarchy):
#   - stop with SIGINT so wf-recorder finalises the file (SIGTERM could leave it truncated);
#   - "Recording saved" notification with a preview frame (ffmpeg, 0.2 s in) and Open / Show in Files actions,
#     like GNOME's "Screencast recorded" and macOS's thumbnail;
#   - $XDG_RUNTIME_DIR/nexus-recording holds "<start epoch>\t<file>" while recording (empty otherwise): the bar
#     shows a red stop button with the elapsed time from it (GNOME top-bar indicator / macOS menu-bar stop);
#   - sound = the monitor of the DEFAULT output (the old `pactl list sources | grep monitor` gave one name per
#     output, so with speakers + HDMI the --audio argument was two lines and wf-recorder failed);
#   - a missing savePath in config.json (jq printed "null") recorded into ./null.

CONFIG_FILE="$HOME/.config/nexusos/config.json"
RECORDING_DIR=$(jq -r '.screenRecord.savePath // empty' "$CONFIG_FILE" 2>/dev/null)
RECORDING_DIR=${RECORDING_DIR/#\~/$HOME}
[[ -n "$RECORDING_DIR" ]] || RECORDING_DIR=$(xdg-user-dir VIDEOS 2>/dev/null)
[[ -n "$RECORDING_DIR" && "$RECORDING_DIR" != "$HOME" ]] || RECORDING_DIR="$HOME/Videos"
RUNTIME="${XDG_RUNTIME_DIR:-/tmp}"
STATE="$RUNTIME/nexus-recording"

getdate() { date '+%Y-%m-%d_%H.%M.%S'; }
getaudiooutput() { echo "$(pactl get-default-sink).monitor"; }
getactivemonitor() { hyprctl monitors -j | jq -r '.[] | select(.focused == true) | .name'; }

# One recording at a time, also while the area is still being chosen or the recorder is starting: two at once
# shared $STATE, and the end of the first took the stop button away from the second.
exec 8>"$RUNTIME/nexus-recording.lock"
if [[ $1 == --check ]]; then
    ! pgrep -x wf-recorder >/dev/null && flock -n 8 && [[ -s $STATE ]] && : > "$STATE"
    exit 0
fi
if pgrep -x wf-recorder >/dev/null || ! flock -n 8; then
    # the instance that started it posts "Recording saved" once the file is final; before that, close the area picker
    # Between the two (area chosen, recorder not up yet) there is nothing to end for a moment: then try again, or the
    # recording would start after the user has stopped it.
    for _ in {1..30}; do
        pkill -INT -x wf-recorder || pkill -x slurp || flock -n 8 || { sleep 0.1; continue; }
        break
    done
    # the script that started it may be gone: then nobody else clears the sign
    for _ in {1..50}; do pgrep -x wf-recorder >/dev/null || break; sleep 0.1; done
    # it hears "stop" only when a picture comes, and a screen that is off sends none: without a file nothing is lost
    f=$(cut -f2- "$STATE" 2>/dev/null)
    [[ -n $f && ! -e $f ]] && pkill -KILL -x wf-recorder
    pgrep -x wf-recorder >/dev/null || { flock -n 8 && : > "$STATE"; }
    exit 0
fi
[[ -s $STATE ]] && : > "$STATE" # left by a recorder that was killed
[[ $1 == --stop ]] && exit 0

# never on a locked screen, whoever asks: a stranger could make the computer record sound (Hyprland's word; no answer = locked)
[[ $(timeout 2 hyprctl -j locked 2>/dev/null) == *false* ]] || exit 1

ARGS=("$@")
MANUAL_REGION=""
SOUND_FLAG=0
VOICE_FLAG=0
FULLSCREEN_FLAG=0
OUTPUT=""
for ((i = 0; i < ${#ARGS[@]}; i++)); do
    case "${ARGS[i]}" in
        --region)
            if ((i + 1 < ${#ARGS[@]})); then MANUAL_REGION="${ARGS[i + 1]}"; else
                notify-send -a "Screen recording" "Recording not started" "No region was given." & disown
                exit 1
            fi ;;
        --sound) SOUND_FLAG=1 ;;
        --voice) VOICE_FLAG=1 ;;
        --fullscreen) FULLSCREEN_FLAG=1 ;;
        --output) OUTPUT="${ARGS[i + 1]}" ;; # the screen to record with --fullscreen
    esac
done

mkdir -p "$RECORDING_DIR" || { notify-send -u critical -a "Screen recording" "Recording not started" "Can't create $RECORDING_DIR"; exit 1; }
command -v wf-recorder >/dev/null || { notify-send -u critical -a "Screen recording" "Recording not started" "wf-recorder isn't installed."; exit 1; }
file="$RECORDING_DIR/recording_$(getdate).mp4"

target=()
if [[ $FULLSCREEN_FLAG -eq 1 ]]; then
    target=(-o "${OUTPUT:-$(getactivemonitor)}")
else
    region="$MANUAL_REGION"
    if [[ -z "$region" ]]; then
        command -v slurp >/dev/null || { notify-send -u critical -a "Screen recording" "Recording not started" "slurp isn't installed."; exit 1; }
        region="$(slurp 2>/dev/null 8>&-)" || exit 0 # Esc = cancelled, nothing to say (GNOME / macOS)
    fi
    target=(--geometry "$region")
fi
audio=()
mute="" # no output device, or no sound server: a name that does not exist would end the recording or take another device
if [[ $SOUND_FLAG -eq 1 ]]; then
    dev=$(getaudiooutput 2>/dev/null)
    if pactl list short sources 2>/dev/null | cut -f2 | grep -xF -- "$dev" >/dev/null; then audio=(--audio="$dev"); else mute=$'\nWithout sound: no sound output was found'; fi
fi

voice=""
if [[ $VOICE_FLAG -eq 1 ]]; then
    dev=$(pactl get-default-source 2>/dev/null)
    if [[ $dev == *.monitor ]] || ! pactl list short sources 2>/dev/null | cut -f2 | grep -xF -- "$dev" >/dev/null; then mute+=$'\nWithout your voice: no microphone was found'
    else
        [[ $(LC_ALL=C pactl get-source-mute "$dev" 2>/dev/null) == *yes ]] && mute+=$'\nThe microphone was muted'
        if [[ ${#audio[@]} -eq 0 ]]; then audio=(--audio="$dev"); else voice=$dev; fi
    fi
fi
# wf-recorder takes one source of sound; PipeWire mixes a second one that is linked to the same place. The links go with the recorder.
add_voice() {
    local from to i
    for _ in {1..50}; do
        mapfile -t to < <(pw-link -i 2>/dev/null | grep -E '^wf-recorder[0-9]*:input_')
        ((${#to[@]})) && break
        sleep 0.1
    done
    mapfile -t from < <(pw-link -o 2>/dev/null | grep -F -- "$voice:capture_")
    ((${#from[@]})) || return
    for i in "${!to[@]}"; do pw-link "${from[i % ${#from[@]}]}" "${to[i]}"; done # one channel goes to both sides
}

# the video chip records with a small part of the work, where there is one that can
codec=(--pixel-format yuv420p)
for chip in /dev/dri/renderD*; do
    if timeout 3 ffmpeg -nostdin -loglevel quiet -vaapi_device "$chip" -f lavfi -i color=s=256x256 -frames:v 1 -vf format=nv12,hwupload -c:v h264_vaapi -f null - 8>&-; then
        # -D: every picture, not only the changed ones, or "stop" waits for the next change and the still end is missing
        codec=(-D -r 60 -c h264_vaapi -d "$chip" -F "scale_vaapi=format=nv12:out_range=full:w=trunc(iw/2)*2:h=trunc(ih/2)*2") # some players refuse odd sizes
        break
    fi
done

trap ': > "$STATE"' EXIT
printf '%s\t%s\n' "$(date +%s)" "$file" > "$STATE"
[[ -n $voice ]] && add_voice >/dev/null 2>&1 8>&- &
wf-recorder "${codec[@]}" -f "$file" "${target[@]}" "${audio[@]}" 2>"$RUNTIME/nexus-recording.log" 8>&-
rc=$?
why=""; [[ $(timeout 2 hyprctl -j locked 2>/dev/null) == *true* ]] && why=$'\nStopped because the screen was locked'
: > "$STATE"
trap - EXIT
exec 8>&- # the next recording may start while this one is being announced

if [[ ! -s "$file" ]]; then
    [[ $rc -eq 137 ]] && err="The screen was off." || err=$(grep -iE "error|fail|cannot|invalid" "$RUNTIME/nexus-recording.log" | tail -n 1)
    notify-send -u critical -a "Screen recording" "Recording failed" "${err:-wf-recorder stopped (code $rc) before anything was saved.}"
    rm -f "$file"
    exit 1
fi

thumb="$RUNTIME/nexus-recording-preview.png"
rm -f "$thumb"
ffmpeg -y -loglevel quiet -ss 0.2 -i "$file" -vframes 1 -vf "scale='min(320,iw)':-2" "$thumb" 2>/dev/null
secs=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$file" 2>/dev/null | awk '{ s = int($1); if ($1 > s) s++; print s }')
if [[ -z "$secs" ]] && command -v ffprobe >/dev/null; then # it has no end: the recorder was killed, or the disk was full
    notify-send -u critical -a "Screen recording" "Recording failed" "The file is not complete and can't be played: ${file/#$HOME\//}$why"
    exit 1
fi
len=""
[[ -n "$secs" ]] && len=$(printf ' · %d:%02d' $((secs / 60)) $((secs % 60)))
img=()
[[ -s "$thumb" ]] && img=(-i "$thumb" -h "string:image-path:$thumb")
dir_label="${RECORDING_DIR/#$HOME\//}"
# the shell adds Open / Show in Files / Delete from the hint and runs them (services/Notifications.qml)
notify-send -a "Screen recording" "${img[@]}" -h "string:x-nexus-file:$file" "Recording saved" "$dir_label$len$why$mute"
