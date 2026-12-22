pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

// Shows a key combination as flat key caps, e.g. [Super] [Shift] [T].
RowLayout {
    id: root
    property var keys: []
    property bool muted: false
    spacing: Appearance.spacing.xs

    Repeater {
        model: root.keys
        delegate: Rectangle {
            id: cap
            required property string modelData
            implicitHeight: 26
            implicitWidth: Math.max(26, capText.implicitWidth + 14)
            radius: Appearance.style.radius(6)
            color: root.muted ? "transparent" : Appearance.colors.colLayer1
            border.width: 1
            border.color: Qt.alpha(Appearance.colors.colOutlineVariant, root.muted ? 0.6 : 1)
            StyledText {
                id: capText
                anchors.centerIn: parent
                text: cap.modelData
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: root.muted ? Appearance.colors.colSubtext : Appearance.colors.colOnLayer1
            }
        }
    }
}
