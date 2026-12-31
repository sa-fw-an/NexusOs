import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.themeicons
import qs.modules.common.widgets

// A search field and the installed apps under it, to pick one
ColumnLayout {
    id: root
    property string picked: ""                  // its id
    property real listHeight: 280
    property var isAdded: id => false           // apps that cannot be picked again
    property string addedText: Translation.tr("Added")
    signal chosen(var app)                      // clicked
    signal searched()                           // other words in the field
    signal accepted()                           // double click, or Enter in the field
    readonly property var apps: {
        const q = search.text.trim().toLowerCase();
        return DesktopEntries.applications.values.filter(a => !a.noDisplay && (!q || a.name.toLowerCase().includes(q) || (a.genericName ?? "").toLowerCase().includes(q)))
            .sort((a, b) => a.name.localeCompare(b.name)).slice(0, 200);
    }
    function clear() { search.text = ""; }
    function focusSearch() { search.forceActiveFocus(); }
    spacing: Appearance.spacing.s

    SettingsTextField {
        id: search
        Layout.fillWidth: true
        placeholderText: Translation.tr("Search apps")
        wrapMode: TextEdit.NoWrap
        onAccepted: {
            const first = root.picked || !search.text.trim() ? null : root.apps.find(a => !root.isAdded(a.id));
            if (first) root.chosen(first);
            root.accepted();
        }
        onTextChanged: root.searched()
    }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: root.listHeight
        radius: Appearance.rounding.verysmall
        color: Appearance.m3colors.m3surfaceContainer
        clip: true
        StyledText {
            anchors.centerIn: parent
            visible: root.apps.length === 0
            text: Translation.tr("No apps match “%1”").arg(search.text.trim())
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtext
        }
        ListView {
            anchors.fill: parent
            anchors.margins: Appearance.spacing.xs
            boundsBehavior: Flickable.StopAtBounds
            activeFocusOnTab: true
            keyNavigationEnabled: true
            Keys.onPressed: event => {
                if (event.key !== Qt.Key_Space && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return;
                currentItem?.press();
                event.accepted = true;
            }
            model: root.apps
            delegate: Rectangle {
                id: row
                function press() { mouse.press(); }
                required property var modelData
                readonly property bool added: root.isAdded(modelData.id)
                readonly property bool selected: root.picked === modelData.id
                width: ListView.view.width
                height: 40
                radius: Appearance.rounding.verysmall - 2
                color: selected ? Appearance.colors.colCurrent : mouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Appearance.spacing.s
                    anchors.rightMargin: Appearance.spacing.s
                    spacing: Appearance.spacing.s
                    Image {
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        sourceSize.width: 22
                        sourceSize.height: 22
                        source: ThemeIcons.path(row.modelData.icon, "application-x-executable")
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: row.modelData.name
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: row.selected ? Font.Medium : Font.Normal
                        color: row.added ? Appearance.colors.colSubtext : row.selected ? Appearance.colors.colOnCurrent : Appearance.colors.colOnLayer1
                    }
                    StyledText {
                        visible: row.added
                        text: root.addedText
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colSubtext
                    }
                }
                KeyMouseArea {
                    id: mouse
                    stop: false
                    label: row.modelData.name
                    ring: row.ListView.isCurrentItem && row.ListView.view.activeFocus
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !row.added
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.chosen(row.modelData)
                    onDoubleClicked: root.accepted()
                }
            }
        }
    }
}
