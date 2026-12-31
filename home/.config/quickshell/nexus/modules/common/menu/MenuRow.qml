import QtQuick
import Quickshell.Widgets
import qs.modules.common
import qs.modules.common.widgets

// One row of a shell menu: an action, a separator or a header. Hover, keyboard and press are a flat colour change.
Item {
    id: root
    readonly property bool isMenuRow: true
    property bool shown: true
    property bool separator: false
    property bool header: false
    property bool smallHeader: false
    property string text: ""
    property string icon: ""         // Material symbol
    property string image: ""        // or a picture (tray entries)
    property bool checked: false
    property bool radio: false       // a radio choice shows its empty state too
    property bool partial: false     // half-checked box
    property bool submenu: false
    signal activated()

    readonly property bool hasIcon: root.icon !== "" || root.image !== ""
    readonly property bool selectable: root.shown && root.enabled && !root.separator && !root.header
    readonly property Item host: root.parent?.menuColumn ?? null
    readonly property bool highlighted: root.selectable && root.host?.current === root
    readonly property bool iconColumn: root.host?.iconColumn ?? root.hasIcon
    readonly property real inset: Appearance.spacing.s
    readonly property real textAt: root.inset + (root.iconColumn && !root.header ? 18 + root.inset : 0)
    readonly property string mark: root.submenu ? (root.LayoutMirroring.enabled ? "chevron_left" : "chevron_right") : root.radio ? (root.checked ? "radio_button_checked" : "radio_button_unchecked")
        : root.partial ? "check_indeterminate_small" : root.checked ? "check" : ""
    readonly property color ink: root.highlighted ? Appearance.colors.colOnSelected : Appearance.colors.colOnLayer0

    visible: root.shown
    width: parent?.width ?? implicitWidth
    implicitHeight: root.separator ? Appearance.spacing.s + 1 : root.header ? (root.smallHeader ? 24 : 30) : Appearance.sizes.controlHeight
    implicitWidth: root.separator ? 0 : root.textAt + Math.ceil(label.implicitWidth) + root.inset + (markIcon.visible ? markIcon.width + root.inset : 0)
    opacity: root.enabled ? 1 : 0.38 // an entry the app greys out
    Accessible.role: root.separator ? Accessible.Separator : root.header ? Accessible.StaticText : Accessible.MenuItem
    Accessible.name: root.text
    Accessible.checked: root.checked
    Accessible.onPressAction: if (root.selectable) root.activated()

    Rectangle {
        visible: root.separator
        anchors.verticalCenter: parent.verticalCenter
        x: root.inset
        width: parent.width - root.inset * 2
        height: 1
        color: Appearance.colors.colOutlineVariant
    }
    Rectangle {
        visible: root.highlighted
        anchors.fill: parent
        radius: Math.max(0, Appearance.rounding.small - Appearance.spacing.xs) // concentric with the box
        color: mouse.pressed ? Appearance.colors.colSelectedHover : Appearance.colors.colSelected
    }
    MaterialSymbol {
        visible: root.icon !== ""
        anchors.left: parent.left
        anchors.leftMargin: root.inset
        anchors.verticalCenter: parent.verticalCenter
        text: root.icon
        iconSize: 18
        color: root.highlighted ? root.ink : Appearance.colors.colSubtext
    }
    IconImage {
        visible: root.image !== ""
        anchors.left: parent.left
        anchors.leftMargin: root.inset
        anchors.verticalCenter: parent.verticalCenter
        implicitSize: 18
        asynchronous: true
        mipmap: true
        source: root.image
    }
    StyledText {
        id: label
        anchors.left: parent.left
        anchors.leftMargin: root.textAt
        width: parent.width - root.textAt - root.inset - (markIcon.visible ? markIcon.width + root.inset : 0)
        anchors.verticalCenter: parent.verticalCenter
        visible: !root.separator
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignLeft
        text: root.text
        font.pixelSize: root.smallHeader ? Appearance.font.pixelSize.smaller : Appearance.font.pixelSize.smallie
        font.weight: root.header ? Font.DemiBold : Font.Normal
        color: root.smallHeader ? Appearance.colors.colSubtext : root.ink
    }
    MaterialSymbol {
        id: markIcon
        visible: root.mark !== "" && !root.separator && !root.header
        anchors.right: parent.right
        anchors.rightMargin: root.inset
        anchors.verticalCenter: parent.verticalCenter
        text: root.mark
        iconSize: 18
        color: root.highlighted ? root.ink : root.checked ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: root.selectable
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onEntered: if (root.host) root.host.current = root
        onExited: if (root.highlighted) root.host.current = null
        onClicked: root.activated()
    }
}
