// From impasto (github.com/andreumassanet/impasto), components/Spectrum.qml. GPL-3.0.
import QtQuick
import QtQuick.Layouts
import qs.services.media

import "../theme"

Item {
    id: root

    property bool active: true

    property color barColor: Theme.accent
    property real barWidth: 3
    property real minimum: 3

    property real curve: 0.55

    property real barSpacing: 2

    property int barCount: 8

    // eight averages of the shared spectrum, low to high; flat while nothing sounds
    function level(index: int): real {
        const bars = root.active ? AudioLevels.bars : []
        if (bars.length === 0) return 0
        const from = Math.floor(index * 18 / root.barCount), to = Math.floor((index + 1) * 18 / root.barCount)
        return bars.slice(from, to).reduce((sum, value) => sum + value, 0) / Math.max(1, to - from)
    }

    implicitWidth: root.barCount > 0
        ? root.barCount * root.barWidth + (root.barCount - 1) * root.barSpacing
        : 0
    implicitHeight: 16

    RowLayout {
        anchors.fill: parent
        spacing: root.barSpacing

        Repeater {
            model: root.barCount

            Rectangle {
                required property int index

                readonly property real value: root.level(index)

                Layout.preferredWidth: root.barWidth
                Layout.preferredHeight: root.active
                    ? Math.max(root.minimum,
                        root.height * Math.pow(Math.max(0, value), root.curve))
                    : root.minimum
                Layout.alignment: Qt.AlignVCenter
                radius: width / 2
                color: root.barColor

                Behavior on Layout.preferredHeight {
                    NumberAnimation { duration: 70; easing.type: Easing.OutQuad }
                }
            }
        }
    }
}
