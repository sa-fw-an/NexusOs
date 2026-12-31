pragma ComponentBehavior: Bound

import QtQuick

// all applications (empty query)
Item {
    id: gridWrap
    required property var spot
    required property ListModel apps
    required property ListModel frequent
    readonly property alias view: grid
    readonly property alias scroll: scrollAnim
    y: gridWrap.spot.fieldHeight + 1
    x: gridWrap.spot.railW
    width: parent.width - x - 8
    visible: gridWrap.spot.view === "apps"

    GridView {
        id: grid
        anchors.fill: parent
        anchors.leftMargin: Math.floor((parent.width - gridWrap.spot.gridCols * gridWrap.spot.cellW) / 2)
        anchors.rightMargin: anchors.leftMargin
        anchors.bottomMargin: 6
        model: gridWrap.apps
        cellWidth: gridWrap.spot.cellW
        cellHeight: gridWrap.spot.cellH
        clip: true
        reuseItems: true
        cacheBuffer: gridWrap.spot.cellH * 2
        boundsBehavior: Flickable.StopAtBounds
        interactive: !gridWrap.spot.menuEntry
        onMovementStarted: scrollAnim.stop()

        header: Column {
            width: grid.width
            Item {
                width: parent.width
                height: gridWrap.spot.headerHeight
                visible: gridWrap.spot.freqCount > 0
                Text {
                    x: 12; anchors.bottom: parent.bottom; anchors.bottomMargin: 5
                    text: "Frequently used"
                    font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.small; font.weight: Font.DemiBold
                    color: Tokens.colOnLayer1
                }
            }
            Row {
                visible: gridWrap.spot.freqCount > 0
                bottomPadding: 4
                Repeater {
                    model: gridWrap.frequent
                    delegate: AppCell {
                        spot: gridWrap.spot
                        required property int index
                        uIndex: index
                    }
                }
            }
            Item {
                width: parent.width
                height: gridWrap.spot.headerHeight
                Text {
                    x: 12; anchors.bottom: parent.bottom; anchors.bottomMargin: 5
                    text: "Apps"
                    font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.small; font.weight: Font.DemiBold
                    color: Tokens.colOnLayer1
                }
            }
        }

        delegate: AppCell {
            spot: gridWrap.spot
            required property int index
            uIndex: gridWrap.spot.freqCount + index
        }

        Anim { id: scrollAnim; target: grid; property: "contentY"; type: Anim.StandardSmall }

        // mouse wheel: eased steps (touchpad pixel scrolling passes through to the GridView)
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            onWheel: wheel => {
                if (wheel.phase !== Qt.NoScrollPhase || wheel.angleDelta.y === 0) { wheel.accepted = false; return }
                const minY = grid.originY
                const maxY = Math.max(minY, grid.originY + grid.contentHeight - grid.height)
                const base = scrollAnim.running ? scrollAnim.to : grid.contentY
                const to = Math.max(minY, Math.min(maxY, base - wheel.angleDelta.y / 120 * gridWrap.spot.cellH))
                if (to === grid.contentY) return
                scrollAnim.to = to
                scrollAnim.restart()
            }
        }
    }

    // the app screen has no footer: what was just done, or went wrong, is said here
    Rectangle {
        z: 1
        visible: gridWrap.spot.toast !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        width: Math.min(parent.width - 24, said.implicitWidth + 24)
        height: Tokens.size.control
        radius: Tokens.radius.small
        color: Tokens.m3surfaceContainerHigh
        border.width: 1
        border.color: Tokens.colHairline
        Text {
            id: said
            anchors.fill: parent
            anchors.leftMargin: 12; anchors.rightMargin: 12
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            text: gridWrap.spot.toast
            textFormat: Text.PlainText
            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie
            color: gridWrap.spot.toastBad ? gridWrap.spot.cError : gridWrap.spot.cText
        }
    }
}
