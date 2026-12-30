pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common.act

Singleton {
    id: root
    
    signal requestCenter(string identifier)

    readonly property list<var> availableWidgets: [
        { identifier: "crosshair", name: Translation.tr("Crosshair"), materialSymbol: "point_scan" },
        { identifier: "fpsLimiter", name: Translation.tr("Frame rate limit"), materialSymbol: "animation" },
        { identifier: "floatingImage", name: Translation.tr("Floating picture"), materialSymbol: "imagesmode" },
        { identifier: "recorder", name: Translation.tr("Recorder"), materialSymbol: "screen_record" },
        { identifier: "resources", name: Translation.tr("System load"), materialSymbol: "browse_activity" },
        { identifier: "notes", name: Translation.tr("Notes"), materialSymbol: "note_stack" },
        { identifier: "volumeMixer", name: Translation.tr("Volume mixer"), materialSymbol: "volume_up" },
    ]
    
    readonly property bool hasPinnedWidgets: root.pinnedWidgetIdentifiers.length > 0

    // set by Overlay.qml: how much of the overlay is there (0 to 1), and whether anything of it is (also while it leaves)
    property real fade: 0
    property bool present: false

    // for what takes a picture of the screen: closes the overlay and starts the program when it has faded out.
    // `fail`: the message when it does not work (Act.run)
    property var next: null // { cmd, fail }
    function closeAnd(cmd: var, fail = "") {
        root.next = { cmd: cmd, fail: fail };
        GlobalStates.overlayOpen = false;
        if (!root.present) root.gone(); // pressed on a pinned widget: nothing has to fade
    }
    function gone() { if (root.next) afterFrame.restart(); } // by Overlay.qml
    Timer {
        id: afterFrame
        interval: 50
        onTriggered: {
            const n = root.next;
            root.next = null;
            if (n.fail) Act.run(n.cmd, n.fail);
            else Quickshell.execDetached(n.cmd);
        }
    }

    property list<string> pinnedWidgetIdentifiers: []
    property list<var> clickableWidgets: []

    function pin(identifier: string, pin = true) {
        if (pin) {
            if (!root.pinnedWidgetIdentifiers.includes(identifier)) {
                root.pinnedWidgetIdentifiers.push(identifier)
            }
        } else {
            root.pinnedWidgetIdentifiers = root.pinnedWidgetIdentifiers.filter(id => id !== identifier)
        }
    }

    function registerClickableWidget(widget: var, clickable = true) {
        if (clickable) {
            if (!root.clickableWidgets.includes(widget)) {
                root.clickableWidgets.push(widget)
            }
        } else {
            root.clickableWidgets = root.clickableWidgets.filter(w => w !== widget)
        }
    }
}
