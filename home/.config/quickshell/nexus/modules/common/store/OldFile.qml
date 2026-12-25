import QtQuick
import Quickshell
import Quickshell.Io

// A file whose contents now live in another one. The new owner reads it once, writes what is missing into its own file
// and calls retire() when that is on the disk: the old file is renamed to <file>.merged, never deleted.
Scope {
    id: root
    property string path: ""
    function text() { file.path = root.path; return file.text(); }
    function retire() {
        Quickshell.execDetached(["sh", "-c", "n=$1.merged; [ ! -e \"$n\" ] || n=$n-$(date +%s); mv -n -- \"$1\" \"$n\"", "sh", root.path]);
    }
    FileView { id: file; preload: false; blockAllReads: true; printErrors: false }
}
