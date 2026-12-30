import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.motion

// NexusOS power menu button (SessionScreen.qml): a big round tonal button - circle at rest, a cookie
// under the pointer / keyboard focus (MaterialShape morph), a red 3 s countdown ring while armed,
// a muted circle with a tooltip when disabled.
ColumnLayout {
    id: pc
    property var item: ({})
    property bool focused: false
    property bool armed: false
    property real progress: 0
    readonly property bool disabled: pc.item.disabled ?? false
    readonly property bool hovered: mouse.containsMouse
    readonly property bool marked: (pc.focused || pc.hovered) && !pc.disabled
    // (caelestia modules/session/Content.qml: `radius: pressed ? medium : ...` - a press tightens the
    // shape): the cookie and its icon squeeze while held and spring back on release; disabled ones don't react
    readonly property bool pressed: mouse.containsPress && !pc.disabled
    signal clicked()
    Accessible.role: Accessible.Button
    Accessible.name: pc.item.label ?? ""
    Accessible.description: pc.item.tip ?? ""
    Accessible.focused: pc.focused
    Accessible.onPressAction: if (!pc.disabled) pc.clicked()
    spacing: Appearance.spacing.s

    Item {
        Layout.alignment: Qt.AlignHCenter
        implicitWidth: 96
        implicitHeight: 96
        MaterialShape {
            anchors.centerIn: parent
            implicitSize: 88
            scale: pc.pressed ? 0.9 : 1
            Behavior on scale { Anim { type: Anim.FastSpatial } }
            // the cookie belongs to the button Enter presses: one that is off stays a plain circle
            shape: pc.marked || pc.armed ? pc.item.shape : MaterialShape.Shape.Circle
            // M3 disabled spec: a disabled button keeps its container and only its content drops to 0.38
            // armed: a normal button; the ring, the label and the message carry the error colour
            color: pc.marked && !pc.armed ? Appearance.colors.colSelected : Appearance.colors.colSecondaryContainer
            Behavior on color { CAnim { baseDuration: Appearance.animation.motion.defaultEffects } }
        }
        MaterialSymbol {
            anchors.centerIn: parent
            text: pc.item.icon ?? ""
            iconSize: 34
            fill: 1
            scale: pc.pressed ? 0.9 : 1
            Behavior on scale { Anim { type: Anim.FastSpatial } }
            opacity: pc.disabled ? 0.38 : 1
            color: pc.armed ? Appearance.colors.colError
                : pc.marked ? Appearance.colors.colOnSelected : Appearance.colors.colOnSecondaryContainer
        }
        Shape { // 3 s countdown ring
            anchors.fill: parent
            visible: pc.armed
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Appearance.colors.colError
                strokeWidth: 3
                capStyle: ShapePath.RoundCap
                fillColor: "transparent"
                PathAngleArc {
                    centerX: 48; centerY: 48; radiusX: 46.5; radiusY: 46.5
                    startAngle: -90
                    sweepAngle: 360 * (1 - pc.progress)
                }
            }
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: pc.disabled ? Qt.ArrowCursor : Qt.PointingHandCursor
            onClicked: pc.clicked()
        }
        StyledToolTip {
            text: pc.item.tip ?? ""
            extraVisibleCondition: (pc.item.tip ?? "") !== "" && mouse.containsMouse
        }
    }
    StyledText {
        Layout.alignment: Qt.AlignHCenter
        text: pc.item.label ?? ""
        font.pixelSize: Appearance.font.pixelSize.normal
        // the label answers the pointer as well as the keyboard (primary while hovered/focused)
        font.weight: pc.focused || (pc.hovered && !pc.disabled) ? Font.Medium : Font.Normal
        // caelestia session: the focused container carries focus, the label keeps its colour: colPrimary has lower
        // contrast than the unfocused label on the light scrim
        color: pc.armed ? Appearance.colors.colError : Appearance.colors.colOnLayer0
        opacity: pc.disabled ? 0.38 : 1
    }
    StyledText { // why a button is off, visible without hovering ("Off while serving")
        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: -4
        visible: (pc.item.note ?? "") !== ""
        text: pc.item.note ?? ""
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
    }
}
