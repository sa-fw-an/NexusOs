pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// Options toolbar
Toolbar {
    id: root

    // Use a synchronizer on these
    property var action
    property var selectionMode
    // Signals
    signal dismiss()

    ToolbarTabBar {
        id: tabBar
        tabButtonList: [
            {"icon": "activity_zone", "name": Translation.tr("Rect")},
            {"icon": "gesture", "name": Translation.tr("Circle")}
        ]
        // two-way sync without a binding loop: the index is set imperatively from selectionMode, and the
        // user's tab choice writes selectionMode back only when it differs
        function indexFor(mode) { return mode === RegionSelection.SelectionMode.RectCorners ? 0 : 1; }
        Component.onCompleted: tabBar.currentIndex = tabBar.indexFor(root.selectionMode)
        Connections {
            target: root
            function onSelectionModeChanged() {
                const i = tabBar.indexFor(root.selectionMode);
                if (tabBar.currentIndex !== i) tabBar.currentIndex = i;
            }
        }
        onCurrentIndexChanged: {
            const m = currentIndex === 0 ? RegionSelection.SelectionMode.RectCorners : RegionSelection.SelectionMode.Circle;
            if (root.selectionMode !== m) root.selectionMode = m;
        }
    }
}
