#!/bin/sh
# @title Empty trash
# @icon delete_sweep
# @mode silent
# asks first, with Nautilus' own "Empty all items from Trash?" dialog (org.gnome.Nautilus.FileOperations2
# EmptyTrash with ask_confirmation, the call Dash to Dock's trash icon makes).
n=$(gio list trash:/// 2>/dev/null | wc -l)
[ "$n" -gt 0 ] || { echo "The trash is already empty"; exit 0; }
gdbus call --session --dest org.gnome.Nautilus --object-path /org/gnome/Nautilus/FileOperations2 \
    --method org.gnome.Nautilus.FileOperations2.EmptyTrash true "{}" >/dev/null 2>&1 \
    || { echo "Couldn't reach Files to empty the trash"; exit 1; }
# Files answers this call before you answer its question, so wait for the trash itself (Spotlight waits 30 s at most)
i=0
while [ $i -lt 25 ]; do
    sleep 1; i=$((i + 1))
    [ "$(gio list trash:/// 2>/dev/null | wc -l)" -gt 0 ] || { echo "Trash emptied"; exit 0; }
done
echo "The trash is not empty"
