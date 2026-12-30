import qs.modules.common.motion
import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// Plain round icon button for a SurfaceHeader (the Settings header buttons): transparent until hover,
// hover colLayer1Hover; `danger` (close) hovers errorContainer.
Rectangle {
    id: root
    // (DMS dux-qml-common DFab / SettingsDropdownRow: every control names itself for AT-SPI / Orca)
    Accessible.role: Accessible.Button
    Accessible.name: root.tooltip !== "" ? root.tooltip : root.icon.replace(/_/g, " ")
    Accessible.focusable: true
    Accessible.onPressAction: root.clicked()
    property string icon: "close"
    property string tooltip: ""
    property string shortcut: "" // shown behind the tooltip
    property bool danger: false
    property bool tabStop: true // window controls say false, as in GNOME: Tab, Tab, Tab, Enter closed the window
    property real iconSize: 20
    property real fill: 0
    property color iconColor: Appearance.colors.colOnLayer0
    readonly property bool hovered: mouse.containsMouse
    signal clicked()

    implicitWidth: Appearance.sizes.controlHeight
    implicitHeight: Appearance.sizes.controlHeight
    radius: height / 2
    activeFocusOnTab: root.tabStop
    color: mouse.containsPress ? (root.danger ? Appearance.colors.colErrorContainer : Appearance.colors.colLayer1Active)
        : mouse.containsMouse ? (root.danger ? Qt.alpha(Appearance.colors.colErrorContainer, 0.8) : Appearance.colors.colLayer1Hover)
        : "transparent"
    Behavior on color {
        CAnim { baseDuration: Appearance.animation.motion.fastEffects }
    }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (!event.isAutoRepeat) root.clicked();
            event.accepted = true;
        }
    }

    MaterialSymbol {
        anchors.centerIn: parent
        text: root.icon
        iconSize: root.iconSize
        fill: root.fill
        color: root.danger && mouse.containsMouse ? Appearance.colors.colOnErrorContainer : root.iconColor
    }
    Rectangle { // keyboard focus ring
        anchors.fill: parent
        visible: root.activeFocus
        color: "transparent"
        radius: root.radius
        border.width: 2
        border.color: Appearance.colors.colFocus
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
    StyledToolTip {
        text: root.tooltip
        keys: root.shortcut
        extraVisibleCondition: root.tooltip.length > 0 && mouse.containsMouse
    }
}
