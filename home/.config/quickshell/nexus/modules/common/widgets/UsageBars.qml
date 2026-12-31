pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.common
import qs.modules.common.motion

// A plain bar chart for time spent: two hairlines with their value at the right, a name under each bar. A bar can be
// pointed at (its value in a bubble), clicked, or reached with the arrow keys.
Item {
    id: root
    LayoutMirroring.enabled: false // time runs left to right, and the bars are placed by x
    LayoutMirroring.childrenInherit: true

    property var values: []             // seconds
    property var labels: []             // one per bar, "" = none
    property real ceiling: 3600         // value of the top line
    property var valueText: v => `${v}` // for the lines and the bubble
    property var nameText: i => ""      // for the bubble and screen readers
    property int selected: -1
    property int now: -1                // bars after this one have not happened yet
    property bool interactive: true
    property bool lines: true
    property real gap: values.length > 12 ? 3 : 12
    property real barRadius: Appearance.rounding.unsharpenmore
    property color barColor: Appearance.colors.colPrimary
    property color lineColor: Appearance.colors.colSeparator
    property color textColor: Appearance.colors.colSubtext
    property string fontFamily: Appearance.font.family.main
    signal picked(int index)

    readonly property real plotHeight: height - (labels.some(l => l !== "") ? 22 : 0)
    readonly property real plotWidth: width - (lines ? 52 : 0)
    readonly property real slot: values.length > 0 ? plotWidth / values.length : 0
    readonly property int pointed: pointer.containsMouse ? (pointer.ahead ? -1 : pointer.over) : activeFocus ? cursor : -1
    property int cursor: -1

    activeFocusOnTab: root.interactive
    onActiveFocusChanged: if (root.activeFocus && !pointer.pressed) root.cursor = root.selected >= 0 ? root.selected : root.now >= 0 ? root.now : 0
    Keys.onPressed: event => {
        const n = root.values.length, k = event.key;
        if (k === Qt.Key_Left) root.cursor = Math.max(0, root.cursor - 1);
        else if (k === Qt.Key_Right) root.cursor = Math.min(root.now >= 0 ? root.now : n - 1, root.cursor + 1);
        else if ((k === Qt.Key_Space || k === Qt.Key_Return || k === Qt.Key_Enter) && root.cursor >= 0) {
            if (!event.isAutoRepeat && root.cursor < n) root.picked(root.cursor);
        }
        else return;
        event.accepted = true;
    }

    Repeater { // lines at the top, the middle and the foot
        model: root.lines ? 3 : 0
        Item {
            id: line
            required property int index
            y: Math.round(index * (root.plotHeight - 1) / 2)
            width: root.width
            height: 1
            Rectangle { width: root.plotWidth; height: 1; color: root.lineColor }
            StyledText {
                visible: line.index < 2
                anchors.right: parent.right
                y: line.index === 0 ? -2 : -height / 2
                text: root.valueText(root.ceiling * (2 - line.index) / 2)
                font.family: root.fontFamily
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: root.textColor
            }
        }
    }
    Repeater {
        model: root.values.length
        Item {
            id: cell
            required property int index
            readonly property real value: root.values[index] ?? 0
            readonly property bool dim: root.selected >= 0 && root.selected !== index
            x: index * root.slot
            width: root.slot
            height: root.height
            Accessible.role: Accessible.StaticText
            Accessible.name: `${root.nameText(cell.index)}: ${root.valueText(cell.value)}`
            Rectangle { // the bar that is pointed at, also an empty one
                visible: root.pointed === cell.index
                anchors.horizontalCenter: parent.horizontalCenter
                width: bar.width
                height: root.plotHeight
                radius: bar.topLeftRadius
                color: Qt.alpha(root.barColor, 0.12)
            }
            Rectangle {
                id: bar
                readonly property real r: Math.min(root.barRadius, width / 2, height)
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(36, Math.max(2, Math.round(root.slot - root.gap)))
                height: cell.value > 0 ? Math.max(3, Math.min(1, cell.value / root.ceiling) * root.plotHeight) : 0
                y: root.plotHeight - height
                topLeftRadius: r
                topRightRadius: r
                color: root.barColor
                opacity: cell.dim ? 0.35 : 1
                Behavior on height { Anim { type: Anim.Standard } }
                Behavior on opacity { Anim { type: Anim.FastEffects } }
            }
            StyledText {
                visible: text !== ""
                anchors.bottom: parent.bottom
                // the names of single hours start at their bar, the names of days stand under it
                x: root.values.length > 12 ? Math.round((parent.width - bar.width) / 2) : Math.round((parent.width - width) / 2)
                text: root.labels[cell.index] ?? ""
                font.family: root.fontFamily
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: root.selected === cell.index ? Font.DemiBold : Font.Normal
                color: root.textColor
            }
        }
    }
    MouseArea {
        id: pointer
        readonly property int over: root.slot > 0 ? Math.max(0, Math.min(root.values.length - 1, Math.floor(mouseX / root.slot))) : -1
        readonly property bool ahead: root.now >= 0 && over > root.now
        enabled: root.interactive
        visible: root.interactive
        width: root.plotWidth
        height: root.height
        hoverEnabled: true
        cursorShape: pointer.ahead ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: if (!pointer.ahead) { root.cursor = over; root.picked(over); }
    }
    Rectangle { // bubble
        readonly property int at: root.pointed
        visible: at >= 0 && at < root.values.length
        z: 5
        x: Math.max(0, Math.min(root.width - width, (at + 0.5) * root.slot - width / 2))
        y: Math.max(-height - 2, root.plotHeight - Math.min(1, (root.values[at] ?? 0) / root.ceiling) * root.plotHeight - height - 6)
        width: words.implicitWidth + 20
        height: words.implicitHeight + 10
        radius: Appearance.rounding.verysmall
        color: Appearance.colors.colTooltip
        StyledText {
            id: words
            anchors.centerIn: parent
            text: parent.visible ? `${root.nameText(parent.at)} · ${root.valueText(root.values[parent.at] ?? 0)}` : ""
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colOnTooltip
        }
    }
}
