pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// "Install apps": qs -c nexus ipc call apps open "" (or words to look for). Closed, nothing but the IPC name exists here.
Scope {
    id: root
    property string words: ""

    IpcHandler {
        target: "apps"
        function open(words: string): string {
            root.words = words;
            if (loader.item) loader.item.raise(words);
            else loader.active = true;
            return "ok";
        }
    }
    LazyLoader {
        id: loader
        component: AppsWindow {
            first: root.words
            onGone: {
                loader.active = false;
                Qt.callLater(() => gc());
            }
        }
    }
}
