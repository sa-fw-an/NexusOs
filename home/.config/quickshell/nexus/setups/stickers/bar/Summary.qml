// From impasto (github.com/andreumassanet/impasto), bar/island/IslandSummary.qml. GPL-3.0.
import QtQuick
import qs.services
import "../theme"
import "../services"
import "../components"

Item {
    id: root

    required property var bar

    // the one that matters most is the big one, the others wait in the strip below
    readonly property var activities: [MediaService.available ? "media" : "", TimerService.running ? "timer" : "", WeatherService.available ? "weather" : ""].filter(id => id !== "")
    readonly property string face: root.activities[0] ?? "clock"
    readonly property var strip: TimerService.running ? root.activities.slice(1) : [...root.activities.slice(1), "timer"]
    readonly property int margin: 19
    readonly property int square: 112
    readonly property int faceHeight: root.square + 2 * root.margin

    implicitWidth: root.face === "clock" ? time.width + 330 : root.margin + root.square + 16 + (root.face === "media" ? 240 : 200) + 28 + time.width + root.margin + 4
    implicitHeight: root.faceHeight + (root.strip.length > 0 ? 34 : 0)

    Uses { weather: true }

    function title(id: string): string {
        return id === "media" ? MediaService.title : id === "timer" ? TimerService.label
            : [`${WeatherService.temperature}°`, WeatherService.description].filter(part => part !== "").join(" · ")
    }
    function line(id: string): string {
        return id === "media" ? (MediaService.artist || MediaService.identity) : id === "timer" ? TimerService.display
            : [WeatherService.place, WeatherService.range].filter(part => part !== "").join(" · ")
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.bar.open(root.face === "clock" ? "calendar" : root.face)
    }

    Item {
        id: slot
        x: root.margin
        y: root.margin
        width: root.square
        height: root.square
        visible: root.face !== "clock"

        CoverArt {
            anchors.fill: parent
            visible: root.face === "media"
        }
        RingIndicator {
            anchors.fill: parent
            anchors.margins: 6
            visible: root.face === "timer"
            thickness: 10
            progress: TimerService.progress
            trackColor: Theme.indicatorDim
            fillColor: Theme.indicatorTimer
        }
        Text {
            anchors.centerIn: parent
            visible: root.face === "weather"
            text: WeatherService.glyph
            font.family: Theme.fontMono
            font.pixelSize: Math.round(slot.width * 0.78)
            color: Theme.text
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.bar.open(root.face)
        }
    }

    Column {
        anchors.left: slot.right
        anchors.leftMargin: 16
        anchors.right: time.left
        anchors.rightMargin: 28
        anchors.verticalCenter: slot.verticalCenter
        visible: root.face !== "clock"
        spacing: 4

        Text {
            width: parent.width
            text: root.title(root.face)
            textFormat: Text.PlainText
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeMedium
            font.weight: Font.Bold
            color: Theme.text
        }
        Text {
            width: parent.width
            visible: text !== ""
            text: root.line(root.face)
            textFormat: Text.PlainText
            elide: Text.ElideRight
            font.family: root.face === "timer" ? Theme.fontMono : Theme.fontFamily
            font.pixelSize: Theme.fontSizeRegular
            color: Theme.textMuted
        }
        Item {
            width: 1
            height: 8
            visible: controls.visible
        }
        Row {
            id: controls
            visible: root.face !== "weather"
            x: -8
            spacing: 4

            IconButton { visible: root.face === "media"; round: true; icon: "󰒮"; name: Tr.t("Previous"); iconSize: 17; enabled: MediaService.canPrevious; onClicked: MediaService.previous() }
            IconButton { visible: root.face === "media"; round: true; icon: MediaService.playing ? "󰏤" : "󰐊"; name: MediaService.playing ? Tr.t("Pause") : Tr.t("Play"); iconSize: 22; onClicked: MediaService.toggle() }
            IconButton { visible: root.face === "media"; round: true; icon: "󰒭"; name: Tr.t("Next"); iconSize: 17; enabled: MediaService.canNext; onClicked: MediaService.next() }
            IconButton { visible: root.face === "timer"; round: true; icon: TimerService.paused ? "󰐊" : "󰏤"; name: TimerService.action; iconSize: 22; onClicked: TimerService.toggle() }
            IconButton { visible: root.face === "timer"; round: true; icon: "󰑐"; name: Tr.t("Reset"); iconSize: 17; onClicked: TimerService.cancel() }
        }
    }

    Item {
        id: time
        x: root.width - width - root.margin - 4
        anchors.verticalCenter: slot.verticalCenter
        width: Math.max(figure.width, day.width)
        height: figure.height + (day.visible ? 16 : 0)

        Row {
            id: figure
            spacing: 6

            // "9:41 PM": the half of the day stays small beside the figure
            readonly property var parts: DateTime.clockTime.split(" ")

            Text {
                id: hour
                text: figure.parts[0]
                font.family: Theme.fontFamily
                font.pixelSize: 62
                font.weight: Font.Black
                font.letterSpacing: -2
                font.features: { "tnum": 1 }
                color: Theme.text
            }
            Text {
                visible: text !== ""
                anchors.baseline: hour.baseline
                text: figure.parts.slice(1).join(" ")
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Font.Bold
                color: Theme.textMuted
            }
        }
        Text {
            id: day
            anchors.right: figure.right
            anchors.rightMargin: 4
            y: figure.height - 8
            visible: root.face !== "clock"
            text: Tr.date(DateTime.now, "dddd d MMMM")
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.weight: Font.DemiBold
            color: Theme.textMuted
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.bar.open("calendar")
        }
    }

    Row { // the days round today
        anchors.left: parent.left
        anchors.leftMargin: root.margin + 6
        anchors.verticalCenter: slot.verticalCenter
        anchors.verticalCenterOffset: 3
        spacing: 24
        visible: root.face === "clock"

        Repeater {
            model: 5

            Column {
                id: day5
                required property int index
                readonly property date date: { const d = new Date(DateTime.now); d.setDate(d.getDate() + day5.index - 2); return d }
                readonly property bool today: day5.index === 2
                spacing: 4

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: day5.today ? Tr.date(day5.date, "ddd").replace(".", "").toUpperCase() : Tr.initial(day5.date)
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Bold
                    color: day5.today ? Theme.accentLine : Theme.textMuted
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    height: 42
                    verticalAlignment: Text.AlignVCenter
                    text: day5.date.getDate()
                    font.family: Theme.fontFamily
                    font.pixelSize: day5.today ? 34 : 22
                    font.weight: day5.today ? Font.Black : Font.DemiBold
                    color: day5.today ? Theme.text : Theme.textMuted
                    opacity: day5.today ? 1 : 0.85
                }
            }
        }
    }

    Row {
        x: root.margin + 2
        y: root.faceHeight - 6
        height: 24
        spacing: 22

        Repeater {
            model: root.strip

            Item {
                id: chip
                required property string modelData
                width: content.width
                height: 24

                Row {
                    id: content
                    height: parent.height
                    spacing: 8

                    RingIndicator {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: chip.modelData === "timer"
                        width: 16
                        height: 16
                        thickness: 2
                        progress: TimerService.progress
                        trackColor: Theme.indicatorDim
                        fillColor: Theme.indicatorTimer
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: chip.modelData === "weather"
                        text: WeatherService.glyph
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeLarge
                        color: Theme.text
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.title(chip.modelData)
                        textFormat: Text.PlainText
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.weight: Font.DemiBold
                        color: Theme.text
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.line(chip.modelData)
                        textFormat: Text.PlainText
                        width: Math.min(implicitWidth, 190)
                        elide: Text.ElideRight
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeSmall
                        font.features: { "tnum": 1 }
                        color: Theme.textMuted
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.bar.open(chip.modelData)
                }
            }
        }
    }
}
