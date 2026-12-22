import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

// Bar popup header (the Settings header look): primary icon + title, body 15 Medium. A trailing colon is
// dropped ("To Do:" -> "To Do"): popups use title / value rows, not label: value pairs.
Row {
    id: root
    required property var icon
    required property var label
    spacing: Appearance.spacing.s

    MaterialSymbol {
        anchors.verticalCenter: parent.verticalCenter
        fill: 1
        text: root.icon
        iconSize: 20
        color: Appearance.colors.colPrimary
    }

    StyledText {
        anchors.verticalCenter: parent.verticalCenter
        text: String(root.label ?? "").replace(/\s*:\s*$/, "")
        font.pixelSize: Appearance.font.pixelSize.small
        font.weight: Font.Medium
        color: Appearance.colors.colOnLayer1
    }
}
