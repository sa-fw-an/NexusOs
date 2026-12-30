import QtQuick
import qs.services
import Quickshell
import Quickshell.Io

// NexusOS file chooser, never Qt's/KDE's own dialog. Images: ~/.local/bin/nexus-pick-image (themed GTK chooser
// with preview); other files: the xdg-desktop-portal FileChooser (GTK backend) via scripts/settings/pick-file.py.
// Call open(); `accepted(path)` on success.
Process {
    id: root
    property string title: Translation.tr("Choose a file")
    property bool images: false
    property bool directory: false // a folder instead of a file
    property list<string> filters: [] // "Name:*.ext;*.ext2"
    property string folder: ""
    signal accepted(string path)

    function open() {
        if (root.running) return;
        if (root.images) {
            root.command = [`${Quickshell.env("HOME")}/.local/bin/nexus-pick-image`, root.title, root.folder || Quickshell.env("HOME")];
        } else {
            const cmd = ["python3", Quickshell.shellPath("scripts/settings/pick-file.py"), "--title", root.title];
            root.filters.forEach(f => cmd.push("--filter", f));
            if (root.folder) cmd.push("--folder", root.folder);
            if (root.directory) cmd.push("--directory");
            root.command = cmd;
        }
        root.running = true;
    }

    stdout: StdioCollector {
        onStreamFinished: {
            const path = text.replace(/\n+$/, ""); // a name may end in a space or hold a new line
            if (path.length > 0) root.accepted(path);
        }
    }
}
