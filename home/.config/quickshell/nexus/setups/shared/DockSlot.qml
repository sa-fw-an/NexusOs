import QtQuick
import qs.services
import qs.modules.common.motion

// One place in a setup's dock: an app of DockApps by its `key`, or a button of the setup's own (`name`, used()).
Item {
    id: cell
    required property DockWindow panel
    required property real icon             // the size of its picture
    property string key: ""
    readonly property var app: cell.key !== "" ? panel?.apps.byKey(cell.key) ?? null : null
    property string name: app ? panel?.apps.name(app) ?? "" : ""
    readonly property int running: app ? app.windows.length : 0
    readonly property bool focused: app ? app.windows.some(w => w.activated) : false
    property color mark: "transparent"      // under an app that runs
    property color markFocused: mark
    property real markHeight: 4
    property real markRadius: 2
    default property alias inner: art.data
    signal used()
    onUsed: if (cell.app) panel.apps.activate(cell.app)
    function more() {
        if (!cell.app) return;
        panel.showMenu(cell, [
            { text: Translation.tr("New window"), icon: "add", action: () => panel.apps.newWindow(cell.app) },
            { text: cell.app.pinned ? Translation.tr("Unpin") : Translation.tr("Pin"), icon: "keep", action: () => panel.apps.togglePin(cell.app) },
            { separator: true },
            { text: Translation.tr("Close"), icon: "close", enabled: cell.running > 0, action: () => panel.apps.closeAll(cell.app) }
        ]);
    }
    width: icon + 4; height: icon + 6
    Item {
        id: art
        width: parent.width; height: cell.icon
        scale: press.pressed ? 0.92 : 1
        y: press.containsMouse ? -3 : 0
        Behavior on y { Anim { type: Anim.FastSpatial } }
        Behavior on scale { Anim { type: Anim.FastSpatial } }
    }
    Rectangle {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: -1 }
        visible: cell.running > 0
        width: cell.focused ? 14 : 4; height: cell.markHeight; radius: cell.markRadius
        color: cell.focused ? cell.markFocused : cell.mark
        Behavior on width { Anim { type: Anim.FastSpatial } }
    }
    MouseArea {
        id: press
        anchors { fill: parent; margins: -4 }
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onContainsMouseChanged: { if (!cell.panel) return; if (containsMouse) cell.panel.over = cell; else if (cell.panel.over === cell) cell.panel.over = null; } // no panel: the setup is changing
        onClicked: mouse => mouse.button === Qt.RightButton ? cell.more() : cell.used()
    }
    Component.onDestruction: if (cell.panel?.over === cell) cell.panel.over = null // its app was closed under the pointer
    Accessible.role: Accessible.Button
    Accessible.name: cell.name
    Accessible.onPressAction: cell.used()
}
