pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// Windows of nexus-open (scripts/open/main.py): what is missing for a file or link. Each is one JSON file in
// $XDG_RUNTIME_DIR/nexus-open; without one, nothing but the IPC name exists here.
Scope {
    id: root
    property var ids: []

    function drop(id: string): void {
        root.ids = root.ids.filter(i => i !== id);
    }

    IpcHandler { // not "show": the command line of qs takes that word for its own
        target: "openWith"
        function ask(id: string): string {
            if (!/^[0-9a-f]{12}$/.test(id)) return "bad id";
            if (root.ids.includes(id)) root.raise(id); // asked again: the window that is there comes to the front
            else root.ids = root.ids.concat([id]);
            return "ok";
        }
    }
    signal raise(string id)

    Variants {
        model: root.ids
        delegate: LazyLoader {
            id: loader
            required property string modelData
            active: true
            component: OpenWithWindow {
                requestId: loader.modelData
                onGone: root.drop(loader.modelData)
                Connections {
                    target: root
                    function onRaise(id) { if (id === loader.modelData) win.raise(); }
                }
                id: win
            }
        }
    }
}
