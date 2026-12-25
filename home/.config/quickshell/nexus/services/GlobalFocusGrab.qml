pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland

/**
 * Manages a HyprlandFocusGrab that's to be shared by all windows.
 * "Persistent" is for windows that should always be included but not closed on dismiss, like bar and onscreen keyboard.
 * "Dismissable" is for stuff like sidebars
 * Only the on-screen keyboard is really let in (see the grab below); the bar never was, and a click on it closes the panel.
 */ 
Singleton {
    id: root

    signal dismissed()

    property list<var> persistent: []
    property list<var> dismissable: []
    property var keyboard: null // the on-screen keyboard's window while it is there: a panel with a grab of its own must let it in, or the first tap closes the panel

    function dismiss() {
        root.dismissable = [];
        root.dismissed();
    }

    Component.onCompleted: {
    }

    function addPersistent(window) {
        if (root.persistent.indexOf(window) === -1) {
            root.persistent.push(window);
        }
    }

    function removePersistent(window) {
        var index = root.persistent.indexOf(window);
        if (index !== -1) {
            root.persistent.splice(index, 1);
        }
    }

    function addDismissable(window) {
        if (root.dismissable.indexOf(window) === -1) {
            root.dismissable.push(window);
        }
    }

    function removeDismissable(window) {
        var index = root.dismissable.indexOf(window);
        if (index !== -1) {
            root.dismissable.splice(index, 1);
        }
    }

    HyprlandFocusGrab {
        id: grab
        // The on-screen keyboard joins only once the grab has begun: at its beginning Hyprland gives the keys to the grabbed window under
        // the pointer. (Asking grab.active in the binding made a loop, and the list stayed as it was: the keyboard never joined.)
        // The bar is not let in: a click on it closes the panel, as anywhere else.
        property bool begun: false
        onActiveChanged: Qt.callLater(() => { grab.begun = grab.active; })
        windows: grab.begun && root.keyboard ? [...root.dismissable, root.keyboard] : [...root.dismissable]
        active: root.dismissable.length > 0
        onCleared: () => {
            root.dismiss();
        }
    }

}
