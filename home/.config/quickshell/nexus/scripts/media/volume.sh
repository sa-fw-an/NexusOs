#!/bin/bash
# volume.sh up|down STEP LIMIT: changes the volume by STEP percent, up to LIMIT (1.5 = 150 %). Up brings a muted sound back.
# wpctl gives every channel the same volume and so ends a left/right balance: with one, each channel keeps its share.
sink=@DEFAULT_AUDIO_SINK@; step=${2:-2}; limit=${3:-1}
[ "$1" = up ] && wpctl set-mute $sink 0
mapfile -t now < <(LC_ALL=C timeout 1 pactl get-sink-volume @DEFAULT_SINK@ 2>/dev/null | grep -oE ': +[0-9]+ /' | grep -oE '[0-9]+')
top=0 low=${now[0]:-0}
for v in "${now[@]}"; do ((v > top)) && top=$v; ((v < low)) && low=$v; done
# at the end of the scale nothing changes, so nobody would tell the shell: the key still gets its answer
full=$(LC_ALL=C awk -v l="$limit" 'BEGIN { printf "%d", l * 65536 - 330 }')
if [ "$1" = up ]; then end=$((top >= full)); else end=$((top == 0)); fi
if [ ${#now[@]} -gt 0 ] && [ $end = 1 ]; then timeout 2 qs -c nexus ipc call osdVolume trigger >/dev/null 2>&1 & fi
if ((top == 0 || (top - low) * 50 <= top)); then # no balance (or no pactl)
    if [ "$1" = up ]; then exec wpctl set-volume $sink "$step%+" -l "$limit"; else exec wpctl set-volume $sink "$step%-"; fi
fi
most=$(LC_ALL=C awk -v l="$limit" 'BEGIN { printf "%d", l * 65536 }')
if [ "$1" = up ]; then to=$((top + step * 65536 / 100)); ((to > most)) && to=$((top > most ? top : most))
else to=$((top - step * 65536 / 100)); ((to < 256)) && to=256; fi # below that nothing is heard, and the balance would be gone at 0
exec pactl set-sink-volume @DEFAULT_SINK@ $(for v in "${now[@]}"; do echo $((v * to / top)); done)
