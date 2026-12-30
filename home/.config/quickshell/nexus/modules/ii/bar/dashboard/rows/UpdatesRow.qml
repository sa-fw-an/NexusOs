import qs.services
import qs.services.dashboard
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import QtQuick
import QtQuick.Layouts
import Quickshell

// Updates waiting, as one line of the Overview; not there while there are none. A click opens Settings › Updates.
Rectangle {
    id: root
    readonly property string label: Updates.count === 1 ? Translation.tr("1 update available") : Translation.tr("%1 updates available").arg(Updates.count)
    function openPage() {
        Dashboard.hide();
        Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "open", "Updates"]);
    }
    visible: Updates.count > 0
    implicitHeight: Appearance.room(40)
    radius: Appearance.rounding.card
    color: Appearance.colors.colCard
    border.width: 1
    border.color: Appearance.colors.colCardBorder
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: root.label
    Accessible.onPressAction: root.openPage()
    Keys.onPressed: event => {
        if (event.key !== Qt.Key_Space && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return;
        root.openPage();
        event.accepted = true;
    }
    HoverLayer { hovered: mouse.containsMouse; pressed: mouse.pressed }
    FocusRing { show: root.activeFocus }
    RowLayout {
        anchors { fill: parent; leftMargin: Appearance.spacing.m; rightMargin: Appearance.spacing.s }
        spacing: Appearance.spacing.s
        MaterialSymbol { text: "system_update_alt"; iconSize: 18; color: Appearance.colors.colOnLayer1 }
        StyledText {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: root.label
            color: Appearance.colors.colOnLayer1
            font.pixelSize: Appearance.font.pixelSize.smallie
        }
        MaterialSymbol { text: Translation.rightToLeft ? "chevron_left" : "chevron_right"; iconSize: 18; color: Appearance.colors.colSubtext }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.openPage()
    }
}
