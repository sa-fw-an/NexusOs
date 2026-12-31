// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/ii/background/widgets/worldclock/WorldClockWidget.qml
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import "../../shapes/faces"

// The time here and in four other places; the gear turns the card over to choose them
Item {
    id: root
    property string size: "m"
    property bool live: true
    property bool preview: false
    readonly property color ink: Appearance.colors.colOnPrimaryContainer
    component Word: StyledText { shouldUseNumberFont: false; color: root.ink; elide: Text.ElideRight }
    component Round: RippleButton {
        property string glyph: ""
        implicitWidth: 30
        implicitHeight: 30
        buttonRadius: 15
        colBackground: Qt.alpha(root.ink, 0.1)
        colBackgroundHover: Qt.alpha(root.ink, 0.2)
        contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; text: parent.glyph; iconSize: 18; color: root.ink }
    }
    Uses { service: Zones; active: root.live && !root.preview }
    Uses { service: Weather; active: root.live && !root.preview }

    Card {
        id: card
        anchors.fill: parent
        transform: Scale { origin.x: card.width / 2; xScale: sheet.cardScale }
        ColumnLayout {
            anchors { fill: parent; margins: 12 }
            spacing: 6
            RowLayout {
                Layout.leftMargin: 4
                spacing: 6
                MaterialSymbol { text: Weather.hasData ? "location_on" : "schedule"; iconSize: 20; color: root.ink; opacity: 0.7 }
                Word { Layout.fillWidth: true; text: Weather.hasData ? Weather.placeName : Translation.tr("World clock"); font.pixelSize: Appearance.cardPx(15); font.weight: Font.Medium }
                Round { glyph: "settings"; Accessible.name: Translation.tr("Choose places"); onClicked: if (!root.preview) { Zones.list(); sheet.show(); } }
            }
            ColumnLayout {
                Layout.fillWidth: true
                Layout.rightMargin: 4
                spacing: -2
                StyledText { Layout.fillWidth: true; horizontalAlignment: Text.AlignRight; text: DateTime.clockTime; font.pixelSize: 38; font.weight: Font.Bold; font.features: ({ "tnum": 1 }); color: Appearance.colors.colPrimary }
                Word { Layout.fillWidth: true; horizontalAlignment: Text.AlignRight; text: DateTime.calendarLocale.toString(DateTime.now, "dddd, d MMMM yyyy"); fontSizeMode: Text.HorizontalFit; minimumPixelSize: 13; font.pixelSize: Appearance.cardPx(13); opacity: 0.9 }
            }
            Item { Layout.fillHeight: true }
            Grid {
                id: grid
                Layout.fillWidth: true
                columns: 2
                spacing: 6
                Repeater {
                    model: Zones.entries
                    Rectangle {
                        id: city
                        required property var modelData
                        readonly property color ink: modelData.day ? Appearance.colors.colOnPrimary : root.ink
                        width: (card.width - 24 - 6) / 2
                        height: 50
                        radius: Appearance.rounding.small
                        color: modelData.day ? Appearance.colors.colPrimary : Qt.alpha(root.ink, 0.08)
                        RowLayout {
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8; topMargin: 6 }
                            Word { Layout.fillWidth: true; text: city.modelData.name; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 12; font.pixelSize: Appearance.cardPx(12); font.weight: Font.Medium; color: city.ink }
                            Word { text: city.modelData.offset; font.pixelSize: 10; color: city.ink; opacity: 0.9 }
                        }
                        RowLayout {
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 8; bottomMargin: 5 }
                            StyledText { Layout.fillWidth: true; text: city.modelData.time; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 13; font.pixelSize: Appearance.cardPx(15); font.weight: Font.Bold; font.features: ({ "tnum": 1 }); color: city.ink }
                            MaterialSymbol { text: city.modelData.day ? "wb_sunny" : "bedtime"; iconSize: 14; color: city.ink }
                        }
                    }
                }
            }
        }
    }

    Sheet {
        id: sheet
        card: root
        minHeight: 336
        content: Component {
            Item {
                id: page
                property int slot: 0
                readonly property var found: {
                    const q = field.text.trim().toLowerCase().replace(/\s+/g, "_");
                    return Zones.all.filter(z => z.toLowerCase().includes(q)).slice(0, 80);
                }
                Round { glyph: "arrow_back"; colBackground: "transparent"; Accessible.name: Translation.tr("Back"); onClicked: sheet.close() }
                Word { anchors { left: parent.left; right: parent.right; leftMargin: 38 } height: 30; verticalAlignment: Text.AlignVCenter; text: Translation.tr("Places"); font.pixelSize: Appearance.cardPx(16); font.weight: Font.Medium }
                Grid {
                    id: slots
                    y: 38
                    width: parent.width
                    columns: 2
                    spacing: 4
                    Repeater {
                        model: Kept.zones
                        RippleButton {
                            required property string modelData
                            required property int index
                            readonly property bool chosen: page.slot === index
                            implicitWidth: (slots.width - 4) / 2
                            implicitHeight: 30
                            buttonRadius: chosen ? 15 : 8
                            colBackground: chosen ? Appearance.colors.colPrimary : Qt.alpha(root.ink, 0.1)
                            colBackgroundHover: chosen ? Appearance.colors.colPrimaryHover : Qt.alpha(root.ink, 0.18)
                            onClicked: { page.slot = index; field.forceActiveFocus(); }
                            contentItem: Word { leftPadding: 4; rightPadding: 4; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: Zones.city(parent.modelData); font.pixelSize: Appearance.cardPx(13); color: parent.chosen ? Appearance.colors.colOnPrimary : root.ink }
                        }
                    }
                }
                Rectangle {
                    id: search
                    y: 112
                    width: parent.width
                    height: 36
                    radius: 18
                    color: Appearance.colors.colSurfaceContainerLow
                    MaterialSymbol { x: 10; anchors.verticalCenter: parent.verticalCenter; text: "search"; iconSize: 18; color: Appearance.colors.colOnLayer1 }
                    StyledTextInput {
                        id: field
                        anchors { fill: parent; leftMargin: 34; rightMargin: 12 }
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        focus: true
                        color: Appearance.colors.colOnLayer1
                        Component.onCompleted: forceActiveFocus()
                        onAccepted: if (page.found.length > 0) page.pick(page.found[0])
                    }
                    Word { anchors.fill: field; verticalAlignment: Text.AlignVCenter; visible: field.text === ""; text: Translation.tr("Search a city"); color: Appearance.colors.colOnLayer1; opacity: 0.9; font.pixelSize: Appearance.cardPx(14) }
                }
                function pick(zone: string): void { Zones.put(page.slot, zone); field.text = ""; page.slot = (page.slot + 1) % 4; }
                Word { visible: page.found.length === 0 && field.text.trim() !== ""; anchors { top: search.bottom; topMargin: 18; horizontalCenter: parent.horizontalCenter } text: Translation.tr("Nothing found"); font.pixelSize: Appearance.cardPx(14); opacity: 0.9 }
                StyledListView {
                    anchors { left: parent.left; right: parent.right; top: search.bottom; bottom: parent.bottom; topMargin: 6 }
                    clip: true
                    model: page.found
                    delegate: RippleButton {
                        required property string modelData
                        width: ListView.view.width
                        implicitHeight: 32
                        buttonRadius: 8
                        colBackgroundHover: Qt.alpha(root.ink, 0.12)
                        onClicked: page.pick(modelData)
                        contentItem: RowLayout {
                            Word { Layout.fillWidth: true; Layout.leftMargin: 6; text: Zones.city(parent.parent.modelData); font.pixelSize: Appearance.cardPx(14) }
                            Word { Layout.rightMargin: 6; text: parent.parent.modelData.split("/")[0]; font.pixelSize: Appearance.cardPx(11); opacity: 0.9 }
                        }
                    }
                }
            }
        }
    }
}
