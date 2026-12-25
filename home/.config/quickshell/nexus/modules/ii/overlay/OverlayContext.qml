pragma Singleton
pragma ComponentBehavior: Bound
import Quickshell
import qs.services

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
