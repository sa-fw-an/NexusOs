import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

RowLayout {
    id: root
    spacing: Appearance.spacing.xs

    // Smaller than in the spec, to save space
    Layout.margins: -8
    Layout.topMargin: 0
}
