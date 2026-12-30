import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

// A small row that opens to show more: what the agent did or thought.
Rectangle {
    id: root
    property string icon
    property string label
    property string detail
    property color iconColor: Appearance.colors.colSubtext
    property bool busy: false
    property bool open: false
    readonly property bool canOpen: root.detail.length > 0
    function toggle() { if (root.canOpen) root.open = !root.open; }

    implicitHeight: column.implicitHeight
    radius: Appearance.rounding.verysmall
    color: mouse.containsMouse && root.canOpen ? Appearance.colors.colLayer1Hover : "transparent"
    border.width: root.activeFocus ? 2 : 1
    border.color: root.activeFocus ? Appearance.colors.colPrimary : Appearance.colors.colHairline
    activeFocusOnTab: root.canOpen
    Accessible.role: Accessible.Button
    Accessible.name: root.label
    Accessible.onPressAction: root.toggle()
    Keys.onReturnPressed: if (root.activeFocus) root.toggle()
    Keys.onEnterPressed: if (root.activeFocus) root.toggle()
    Keys.onSpacePressed: event => { event.accepted = root.activeFocus; if (root.activeFocus) root.toggle(); } // not from the opened text
    Behavior on color { CAnim { baseDuration: Appearance.animation.motion.fastEffects } }

    MouseArea {
        id: mouse
        width: parent.width
        height: row.height
        hoverEnabled: true
        cursorShape: root.canOpen ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.toggle()
    }
    Column {
        id: column
        width: parent.width
        RowLayout {
            id: row
            x: Appearance.spacing.s
            width: parent.width - 2 * Appearance.spacing.s
            height: 32
            spacing: Appearance.spacing.s
            MaterialSymbol {
                text: root.icon
                iconSize: 18
                color: root.iconColor
                opacity: blink.running ? blink.level : 1
                SequentialAnimation { // still working
                    id: blink
                    property real level: 1
                    running: root.busy && root.visible && !Appearance.reduceMotion
                    loops: Animation.Infinite
                    NumberAnimation { target: blink; property: "level"; to: 0.35; duration: 600; easing.type: Easing.InOutSine }
                    NumberAnimation { target: blink; property: "level"; to: 1; duration: 600; easing.type: Easing.InOutSine }
                }
            }
            StyledText {
                Layout.fillWidth: true
                text: root.label
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colOnLayer1
            }
            MaterialSymbol {
                visible: root.canOpen
                text: "keyboard_arrow_down"
                iconSize: 18
                color: Appearance.colors.colSubtext
                rotation: root.open ? 180 : 0
                Behavior on rotation { Anim { type: Anim.FastSpatial } }
            }
        }
        Loader {
            active: root.open
            visible: active
            x: Appearance.spacing.s
            width: parent.width - 2 * Appearance.spacing.s
            sourceComponent: TextEdit {
                text: root.detail
                textFormat: TextEdit.PlainText
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.WrapAnywhere
                bottomPadding: Appearance.spacing.s
                renderType: Text.NativeRendering
                font.family: Appearance.font.family.monospace
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
                selectedTextColor: Appearance.colors.colOnSelected
                selectionColor: Appearance.colors.colSelected
            }
        }
    }
}
