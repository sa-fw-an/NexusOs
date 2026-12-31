// From impasto (github.com/andreumassanet/impasto), bar/island/IslandRest.qml. GPL-3.0.
import QtQuick
import qs.services
import "../theme"
import "../services"
import "../components"

Item {
    id: root

    required property var bar
    readonly property bool pressed: clock.pressed || leading.pressed || trailing.pressed // a click is on its way: nothing may slide in under it
    readonly property var activities: [TimerService.going ? "timer" : "", MediaService.available ? "media" : ""].filter(id => id !== "")
    readonly property bool split: root.activities.length === 1
    readonly property int side: root.activities.length === 0 ? 0 : root.split ? 58 : 90

    Uses { active: MediaService.available; cover: true }

    implicitWidth: Math.ceil(time.implicitWidth) + (root.side > 0 ? 28 : 64) + 2 * root.side
    implicitHeight: Theme.capsuleHeight

    Text {
        id: time
        anchors.centerIn: parent
        text: DateTime.clockTime
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeRegular
        font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
        color: Theme.text

        MouseArea {
            id: clock
            anchors.fill: parent
            anchors.margins: -10
            cursorShape: Qt.PointingHandCursor
            onClicked: root.bar.open("calendar")
        }
    }

    Segment {
        id: leading
        visible: root.side > 0
        width: root.side
        activity: root.activities[0] ?? ""
        part: root.split ? "mark" : "both"
    }
    Segment {
        id: trailing
        visible: root.side > 0
        anchors.right: parent.right
        width: root.side
        activity: root.activities[root.split ? 0 : 1] ?? ""
        part: root.split ? "figure" : "both"
    }

    component Segment: Item {
        id: segment
        property string activity: ""
        property string part: "both"
        readonly property alias pressed: mouse.pressed
        readonly property bool timer: segment.activity === "timer"

        height: Theme.capsuleHeight

        Row {
            anchors.centerIn: parent
            spacing: 7

            RingIndicator {
                visible: segment.timer && segment.part !== "figure"
                anchors.verticalCenter: parent.verticalCenter
                width: 16
                height: 16
                thickness: 2
                progress: TimerService.progress
                trackColor: Theme.indicatorDim
                fillColor: Theme.indicatorTimer
            }
            CoverArt {
                visible: !segment.timer && segment.part !== "figure"
                anchors.verticalCenter: parent.verticalCenter
                width: 20
                height: 20
            }
            Text {
                visible: segment.timer && segment.part !== "mark"
                anchors.verticalCenter: parent.verticalCenter
                text: TimerService.display
                font.family: Theme.fontMono
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.DemiBold
                color: Theme.text
            }
            Spectrum {
                visible: !segment.timer && segment.part !== "mark"
                anchors.verticalCenter: parent.verticalCenter
                height: 14
                barWidth: 2
                minimum: 2
                active: visible && MediaService.playing
                barColor: Theme.indicator
            }
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.bar.open(segment.activity)
        }
    }
}
