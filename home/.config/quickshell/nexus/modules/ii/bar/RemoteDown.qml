import QtQuick
import Quickshell
import qs.services
import qs.services.island
import qs.services.shapes
import qs.modules.common
import qs.modules.common.widgets

// Remote access (sshd + tunnel + Remote Desktop): a sign only while a part of it is down
Item {
    id: root
    property int tipEdges: Edges.Bottom
    readonly property bool down: DynamicIsland.serves && !DynamicIsland.healthy
    readonly property bool shown: root.down && downTimer.passed
    implicitWidth: 16
    implicitHeight: 16
    onDownChanged: if (!root.down) downTimer.passed = false // not onRunningChanged: that also comes when the time is up
    Timer { // a service that only starts again is no warning
        id: downTimer
        property bool passed: false
        interval: 5000
        running: root.down
        onTriggered: passed = true
    }
    MaterialShape {
        anchors.fill: parent
        implicitSize: 16
        shape: Shapes.of("alert")
        color: Appearance.colors.colError
    }
    // hover only (NoButton), so a click on the cookie opens the Dashboard like the rest
    // of the button; the tip opens beside the bar in plain words
    // instead of raw systemd states ("SSH active · Tunnel inactive")
    MouseArea { id: heartMouse; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; acceptedButtons: Qt.NoButton }
    PopupToolTip {
        extraVisibleCondition: heartMouse.containsMouse
        anchorEdges: root.tipEdges
        function word(s) {
            return s === "active" ? Translation.tr("on") : s === "activating" || s === "reloading" ? Translation.tr("starting")
                : s === "failed" ? Translation.tr("failed") : Translation.tr("off");
        }
        text: Translation.tr("SSH %1 · Tunnel %2 · Remote Desktop %3").arg(word(DynamicIsland.health.ssh))
                .arg(word(DynamicIsland.health.tunnel)).arg(word(DynamicIsland.health.rdp))
    }
}
