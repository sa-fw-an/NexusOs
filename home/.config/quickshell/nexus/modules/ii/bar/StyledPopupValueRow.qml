import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

// Bar popup row (a Settings row in small): subtext icon, title 13 colOnLayer1, value right-aligned in
// colSubtext. No colons: a trailing ":" on the label is dropped.
RowLayout {
    id: root
    required property string icon
    required property string label
    required property string value
    spacing: Appearance.spacing.s

    MaterialSymbol {
        text: root.icon
        color: Appearance.colors.colSubtext
        iconSize: 18
    }
    StyledText {
        text: root.label.replace(/\s*:\s*$/, "")
        font.pixelSize: Appearance.font.pixelSize.smallie
        color: Appearance.colors.colOnLayer1
    }
    StyledText {
        Layout.fillWidth: true
        Layout.leftMargin: Appearance.spacing.m
        horizontalAlignment: Text.AlignRight
        visible: root.value !== ""
        font.pixelSize: Appearance.font.pixelSize.smallie
        color: Appearance.colors.colSubtext
        text: root.value
    }
}
