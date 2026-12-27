// From impasto (github.com/andreumassanet/impasto), components/UsageBar.qml. GPL-3.0.
import QtQuick

import "../theme"

Rectangle {
    id: root

    property real progress: 0
    property color fillColor: Theme.accent
    property color trackColor: Theme.surfaceHover

    readonly property real clamped: Math.max(0, Math.min(1, root.progress))

    implicitWidth: 120
    implicitHeight: 6
    radius: height / 2
    color: root.trackColor

    Rectangle {
        height: parent.height
        width: root.clamped <= 0 ? 0 : Math.max(parent.height, parent.width * root.clamped)
        radius: height / 2
        color: root.fillColor

        Behavior on width {
            NumberAnimation { duration: Theme.durationMedium; easing.type: Theme.easing }
        }
        Behavior on color { ColorAnimation { duration: Theme.durationMedium } }
    }
}
