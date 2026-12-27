// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/common/widgets/FlipCard.qml
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.modules.common
import "../../shapes/faces"

// The other side of a card. Desktop widgets get no keys, so it is a window of its own over the card: the card turns away,
// this one turns in at the same place. Esc or a click elsewhere turns it back.
Scope {
    id: root
    required property Item card
    property Component content
    property real minHeight: 0
    property bool open: false
    readonly property real turn: Appearance.reduceMotion ? 1 : 150
    readonly property real cardScale: shown.front
    function show(): void { root.open = true; shown.go(true); }
    function close(): void { shown.go(false); }

    QtObject {
        id: shown
        property real front: 1
        property real back: 0
        function go(there: bool): void { (there ? toFront : toBack).stop(); (there ? toBack : toFront).restart(); }
        property SequentialAnimation there: SequentialAnimation {
            id: toBack
            NumberAnimation { target: shown; property: "front"; to: 0; duration: root.turn; easing.type: Easing.InQuad }
            NumberAnimation { target: shown; property: "back"; to: 1; duration: root.turn; easing.type: Easing.OutQuad }
        }
        property SequentialAnimation again: SequentialAnimation {
            id: toFront
            NumberAnimation { target: shown; property: "back"; to: 0; duration: root.turn; easing.type: Easing.InQuad }
            ScriptAction { script: root.open = false }
            NumberAnimation { target: shown; property: "front"; to: 1; duration: root.turn; easing.type: Easing.OutQuad }
        }
    }

    LazyLoader {
        active: root.open
        component: PanelWindow {
            id: win
            screen: root.card.QsWindow.window?.screen ?? null
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "nexus-setup-sheet"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: root.close() }
            FocusScope {
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: root.close()
                Card {
                    readonly property point at: root.card.mapToItem(null, 0, 0)
                    width: root.card.width
                    height: Math.max(root.card.height, root.minHeight)
                    x: at.x
                    y: Math.max(8, Math.min(at.y, win.height - height - 8))
                    transform: Scale { origin.x: root.card.width / 2; xScale: shown.back }
                    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
                    Loader { anchors { fill: parent; margins: 14 } focus: true; sourceComponent: root.content }
                }
            }
        }
    }
}
