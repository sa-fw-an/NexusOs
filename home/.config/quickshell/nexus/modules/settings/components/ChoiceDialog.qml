pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// One of a long list, found by typing: time zones, languages, regions. Arrows move, Enter takes the highlighted one.
SettingsDialog {
    id: root
    property var options: []          // [{ label, value, note, find }]: note at the right, find = more words it is found by
    property string current: ""
    property string hint: ""          // in the empty search field
    signal picked(string value)
    width: 480

    readonly property var found: {
        const words = search.text.trim().toLowerCase().split(/[\s_]+/).filter(w => w !== "");
        if (words.length === 0) return root.options;
        const hits = root.options.filter(o => { const t = `${o.label} ${o.note ?? ""} ${o.find ?? ""} ${o.value}`.toLowerCase().replace(/_/g, " "); return words.every(w => t.includes(w)); });
        const first = o => o.label.toLowerCase().startsWith(words[0]); // "hindi": Hindi before Fiji Hindi
        return hits.filter(first).concat(hits.filter(o => !first(o)));
    }
    function mark(): void { // Enter without a search keeps what is set
        list.currentIndex = search.text.trim() === "" ? root.options.findIndex(o => o.value === root.current) : 0;
        list.positionViewAtIndex(Math.max(0, list.currentIndex), ListView.Center);
    }
    function take(option: var): void {
        if (!option) return;
        root.close();
        if (option.value !== root.current) root.picked(option.value);
    }
    onOpened: {
        search.text = "";
        root.mark();
        search.forceActiveFocus();
    }

    SettingsTextField {
        id: search
        Layout.fillWidth: true
        placeholderText: root.hint
        wrapMode: TextEdit.NoWrap
        onTextChanged: Qt.callLater(root.mark) // the list follows the text a moment later
        Keys.onDownPressed: list.currentIndex = Math.min(list.count - 1, list.currentIndex + 1)
        Keys.onUpPressed: list.currentIndex = Math.max(0, list.currentIndex - 1)
        onAccepted: root.take(root.found[list.currentIndex])
    }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 320
        radius: Appearance.rounding.verysmall
        color: Appearance.m3colors.m3surfaceContainer
        clip: true
        ListView {
            id: list
            anchors.fill: parent
            anchors.margins: Appearance.spacing.xs
            boundsBehavior: Flickable.StopAtBounds
            model: root.found
            StyledText {
                anchors.centerIn: parent
                visible: search.text.trim() !== "" && list.count === 0
                text: Translation.tr("No results")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property bool current: modelData.value === root.current
                readonly property color ink: current ? Appearance.colors.colOnCurrent : Appearance.colors.colOnLayer1
                width: ListView.view.width
                height: 40
                radius: Appearance.rounding.verysmall - 2
                color: current ? Appearance.colors.colCurrent : mouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                border.width: row.ListView.isCurrentItem && !row.current ? 2 : 0
                border.color: Appearance.colors.colFocus
                Accessible.role: Accessible.ListItem
                Accessible.name: row.modelData.label
                Accessible.onPressAction: root.take(row.modelData)
                StyledText {
                    id: note
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    width: Math.min(implicitWidth, parent.width * 0.45)
                    horizontalAlignment: Text.AlignRight
                    text: row.modelData.note ?? ""
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: row.current ? row.ink : Appearance.colors.colSubtext
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    x: 12
                    width: note.x - 20
                    text: row.modelData.label
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: row.current ? Font.Medium : Font.Normal
                    color: row.ink
                }
                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.take(row.modelData)
                }
            }
        }
    }
    buttons: [
        Item { Layout.fillWidth: true },
        SettingsButton { label: Translation.tr("Cancel"); onClicked: root.close() }
    ]
}
