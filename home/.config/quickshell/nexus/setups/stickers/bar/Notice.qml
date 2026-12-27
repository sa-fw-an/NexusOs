// From impasto (github.com/andreumassanet/impasto), bar/island/NotificationLayer.qml. GPL-3.0.
import QtQuick
import qs.services.dashboard
import qs.services.island
import qs.modules.common.widgets
import "../theme"
import "../services"
import "../components"

// A message, or something that has just happened: charging, a device, a finished download.
Item {
    id: root

    required property var bar
    property var event: null
    readonly property color tint: root.event?.accent === "error" ? Theme.indicatorBad : root.event?.accent === "tertiary" ? Theme.indicatorTimer : Theme.accentLine
    readonly property bool live: root.event?.live === "timer" && TimerService.going
    readonly property real value: root.live ? TimerService.progress : root.event?.value ?? -1
    readonly property string body: root.live ? Tr.t("%1 left").arg(TimerService.display) : root.event?.subtitle ?? ""

    implicitWidth: Math.max(330, Math.min(460, 20 + 44 + 14 + Math.max(title.implicitWidth + (source.visible ? source.implicitWidth + 14 : 0), Math.min(320, line.implicitWidth)) + 22 + (action.visible ? action.width + 14 : 0)))
    implicitHeight: Math.max(74, words.height + 34)

    MouseArea {
        property real startX: 0
        property bool swiped: false
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
        onPressed: event => { startX = event.x; swiped = false }
        onPositionChanged: event => {
            if (swiped || !(pressedButtons & Qt.LeftButton) || Math.abs(event.x - startX) < 40) return
            swiped = true
            DynamicIsland.dismiss()
        }
        onClicked: event => {
            if (swiped) return
            if (event.button === Qt.LeftButton && DynamicIsland.current?.kind === "notification") Dashboard.showNotifications(root.bar.name)
            DynamicIsland.dismiss()
        }
    }

    RingIndicator {
        id: face
        x: 20
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: 3
        width: 42
        height: 42
        thickness: 3
        progress: Math.max(0, root.value)
        trackColor: root.value >= 0 ? Theme.indicatorDim : Theme.surfaceHover
        fillColor: root.tint

        MaterialSymbol {
            anchors.centerIn: parent
            text: root.event?.icon ?? "info"
            fill: 1
            iconSize: 20
            color: root.event?.accent === "error" ? root.tint : Theme.text

            SequentialAnimation on opacity { // under way, with no end in sight
                running: root.value === -2 && root.visible && Theme.lively
                loops: Animation.Infinite
                onRunningChanged: if (!running) parent.opacity = 1
                NumberAnimation { to: 0.4; duration: 900; easing.type: Theme.easing }
                NumberAnimation { to: 1; duration: 900; easing.type: Theme.easing }
            }
        }
    }

    Column {
        id: words
        anchors.left: face.right
        anchors.leftMargin: 14
        anchors.right: action.visible ? action.left : parent.right
        anchors.rightMargin: action.visible ? 14 : 22
        anchors.verticalCenter: face.verticalCenter
        spacing: 2

        Item {
            width: parent.width
            height: title.implicitHeight

            Text {
                id: title
                width: parent.width - (source.visible ? source.width + 12 : 0)
                text: root.event?.title ?? ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeMedium
                font.weight: Font.DemiBold
                color: Theme.text
            }
            Text {
                id: source
                anchors.right: parent.right
                anchors.baseline: title.baseline
                visible: text !== "" && !action.visible
                width: Math.min(implicitWidth, 120)
                elide: Text.ElideRight
                text: [root.event?.source ?? "", (root.event?.more ?? 0) > 0 ? `+${root.event.more}` : ""].filter(part => part !== "").join(" · ")
                textFormat: Text.PlainText
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.textMuted
            }
        }
        Text {
            id: line
            width: parent.width
            visible: text !== "" && text !== title.text
            text: root.body
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            elide: Text.ElideRight
            maximumLineCount: 2
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeRegular
            color: Theme.textMuted
        }
    }

    PillButton {
        id: action
        anchors.right: parent.right
        anchors.rightMargin: 20
        anchors.verticalCenter: face.verticalCenter
        visible: text !== ""
        active: true
        text: root.event?.action?.label ?? ""
        onClicked: DynamicIsland.runAction()
    }
}
