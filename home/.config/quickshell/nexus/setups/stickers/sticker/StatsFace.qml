// From impasto (github.com/andreumassanet/impasto), desktop/faces/sticker/StatsFace.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"

Item {
    id: root

    property string size: "m"
    property bool live: true
    readonly property string family: root.size === "s" ? "2x2" : root.size === "l" ? "4x4" : "4x2"
    property var ink: Theme.stickerInk
    readonly property string seed: "stats"

    readonly property bool square: root.family === "2x2"
    readonly property real side: Math.min(root.width, root.height)
    readonly property bool large: root.family === "4x4"
    readonly property var badges: [
        { word: "CPU", figure: StatsService.known ? `${Math.round(StatsService.cpu)}` : "–", fraction: StatsService.cpu / 100, hue: root.ink.accent },
        { word: "RAM", figure: StatsService.memoryKnown ? `${Math.round(StatsService.memoryFraction * 100)}` : "–", fraction: StatsService.memoryFraction, hue: root.ink.blue },
        StatsService.celsius > 0
            ? { word: "TEMP", figure: `${Math.round(StatsService.celsius)}°`, fraction: StatsService.celsius / 100, hue: root.ink.yellow }
            : { word: Tr.t("LOAD"), figure: StatsService.load.toFixed(1), fraction: StatsService.load / Math.max(1, StatsService.cores), hue: root.ink.yellow }
    ]

    // centre x, centre y and diameter of each badge, as shares of the widget
    readonly property var spots: root.square
        ? [[0.36, 0.36, 0.7], [0.68, 0.69, 0.61], [0.79, 0.24, 0.48]]
        : root.large ? [[0.34, 0.34, 0.64], [0.68, 0.68, 0.6], [0.8, 0.22, 0.4]]
        : [[0.165, 0.48, 0.72], [0.5, 0.53, 0.84], [0.835, 0.48, 0.72]]

    Uses { active: root.live; stats: true }

    Repeater {
        model: 3

        Cut {
            id: badge

            required property int index

            readonly property var entry: root.badges[badge.index]
            readonly property var spot: root.spots[badge.index]

            Tone { id: tone; hue: badge.entry.hue }

            width: root.side * badge.spot[2]
            height: width
            x: root.width * badge.spot[0] - width / 2
            y: root.height * badge.spot[1] - height / 2
            shape: "cookie"
            lobes: 8 + badge.index * 2
            depth: 0.05
            seed: root.seed + badge.entry.word
            fill: tone.fill

            Ring {
                anchors.centerIn: parent
                width: badge.side * 0.66
                height: width
                thickness: badge.side * 0.075
                fraction: badge.entry.fraction
                color: tone.deep
                track: tone.track
            }

            Column {
                anchors.centerIn: parent

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: badge.entry.figure
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.round(badge.side * 0.2)
                    font.weight: Font.Bold
                    color: tone.deep
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: badge.entry.word
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(9, Math.round(badge.side * 0.085))
                    font.weight: Font.Bold
                    font.letterSpacing: 0.8
                    color: tone.deep
                }
            }
        }
    }
}
