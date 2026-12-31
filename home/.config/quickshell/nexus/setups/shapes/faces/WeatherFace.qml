// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/ii/background/widgets/weather/WeatherWidget.qml
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// s: now, m: now with wind, rain, sight and sun, l: the next hours as well
Card {
    id: root
    property string size: "m"
    property bool live: true
    property bool preview: false
    readonly property color ink: Appearance.colors.colOnPrimaryContainer
    readonly property var data_: Weather.data
    readonly property bool ready_: Weather.hasData
    readonly property var hours: (root.data_?.hours ?? []).filter(h => h.ts > DateTime.now.getTime()).slice(0, 6)
    function iconAt(h: var): var { const at = new Date(h.ts); return Weather.conditionFor(Weather.kindOf(h.code), Weather.nightAt(at.getHours() * 60 + at.getMinutes())); }
    function clock(s: var): string { // the service says "04:02 PM", or "No sunset"
        const m = Weather.minutesOf(s, -1);
        return m < 0 ? "--" : Qt.locale().toString(new Date(2000, 0, 1, 0, m), Config.options.time.format);
    }
    readonly property string rain: {
        const h = root.data_?.hours?.filter(q => q.ts <= DateTime.now.getTime()).pop() ?? root.data_?.hours?.[0];
        return h ? `${h.rain}%` : "--";
    }

    Uses { service: Weather; active: root.live && !root.preview }

    component Word: StyledText { shouldUseNumberFont: false; color: root.ink; elide: Text.ElideRight }
    component Sign: MaterialShapeWrappedMaterialSymbol {
        shape: MaterialShape.Shape.Cookie12Sided
        color: Appearance.colors.colPrimary
        colSymbol: Appearance.colors.colOnPrimary
        text: Weather.condition.icon
    }
    component Fact: Row {
        property string icon: ""
        property string text: ""
        spacing: 5
        MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: parent.icon; iconSize: 17; color: Appearance.colors.colPrimary }
        Word { anchors.verticalCenter: parent.verticalCenter; text: parent.text; font.pixelSize: Appearance.cardPx(13); font.weight: Font.Medium }
    }

    Item { // no reading yet: why, and a tap that helps
        anchors.fill: parent
        visible: !root.ready_
        Column {
            anchors.centerIn: parent
            width: parent.width - 32
            spacing: 10
            Sign { anchors.horizontalCenter: parent.horizontalCenter; text: Weather.stateIcon; iconSize: 26; padding: 12 }
            Word { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; maximumLineCount: 2; text: Weather.stateText; font.pixelSize: Appearance.cardPx(13) }
        }
        MouseArea { anchors.centerIn: parent; width: 56; height: 56; cursorShape: Qt.PointingHandCursor; onClicked: Weather.stateAction() }
    }

    Item {
        anchors { fill: parent; margins: 16 }
        visible: root.ready_ && root.size === "s"
        Sign { anchors.right: parent.right; iconSize: 26; padding: 9 }
        Column {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            StyledText { text: root.data_?.temp ?? ""; font.pixelSize: Appearance.cardPx(30); font.weight: Font.Bold; color: root.ink }
            Word { width: parent.width; text: Weather.conditionText; font.pixelSize: Appearance.cardPx(15); opacity: 0.8 }
        }
    }

    ColumnLayout {
        anchors { fill: parent; margins: 18; topMargin: 14; bottomMargin: 14 }
        visible: root.ready_ && root.size !== "s"
        spacing: 0
        RowLayout {
            spacing: 14
            StyledText { text: root.data_?.temp ?? ""; font.pixelSize: 44; font.weight: Font.Bold; color: Appearance.colors.colPrimary }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                Word { Layout.fillWidth: true; text: Weather.conditionText; font.pixelSize: Appearance.cardPx(18); font.weight: Font.DemiBold }
                Word { Layout.fillWidth: true; text: Weather.placeName; font.pixelSize: Appearance.cardPx(15); opacity: 0.9 }
            }
            Sign { iconSize: 30; padding: 13 }
        }
        Item { Layout.fillHeight: true }
        RowLayout {
            Layout.fillWidth: true
            spacing: 0
            Fact { icon: "humidity_mid"; text: root.data_?.humidity ?? "--" }
            Item { Layout.fillWidth: true }
            Fact { icon: "rainy"; text: root.rain }
            Item { Layout.fillWidth: true }
            Fact { icon: "air"; text: root.data_?.wind ?? "--" }
            Item { Layout.fillWidth: true }
            Fact { visible: root.data_?.visib !== undefined; icon: "visibility"; text: root.data_?.visib ?? "" }
            Item { Layout.fillWidth: true }
            Column {
                spacing: 3
                Fact { icon: "wb_twilight"; text: root.clock(root.data_?.sunrise) }
                Fact { icon: "bedtime"; text: root.clock(root.data_?.sunset) }
            }
        }
        Rectangle {
            visible: root.size === "l" && root.hours.length > 0
            Layout.fillWidth: true
            Layout.topMargin: 12
            implicitHeight: Appearance.cardPx(18) + 66
            radius: Appearance.rounding.large
            color: Qt.alpha(root.ink, 0.08)
            Row {
                anchors { fill: parent; margins: 8 }
                Repeater {
                    model: root.size === "l" ? root.hours : []
                    Column {
                        required property var modelData
                        width: parent.width / Math.max(1, root.hours.length)
                        spacing: 3
                        Word { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.locale().toString(new Date(parent.modelData.ts), (Config.options.time.format ?? "").toUpperCase().includes("AP") ? "h AP" : "hh:mm"); font.pixelSize: Appearance.cardPx(12); opacity: 0.9 }
                        MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: root.iconAt(parent.modelData).icon; iconSize: 24; fill: 1; color: Appearance.colors.colPrimary }
                        Word { anchors.horizontalCenter: parent.horizontalCenter; text: parent.modelData.temp; font.pixelSize: Appearance.cardPx(14); font.weight: Font.DemiBold }
                    }
                }
            }
        }
    }
}
