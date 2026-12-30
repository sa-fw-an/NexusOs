// From impasto (github.com/andreumassanet/impasto), desktop/faces/analogue/ClockFace.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"
import "../components"

Card {
    id: root

    Loader {
        anchors.fill: parent
        sourceComponent: root.family === "4x4" ? large : room
    }

    Component {
        id: room

        Instrument {
            plain: true
            size: root.size
            ink: root.ink
            live: root.live
            reading: Tr.date(dial.now, "dddd")
            note: Tr.date(dial.now, "d MMMM yyyy")

            Dial {
                id: dial

                anchors.centerIn: parent
                ink: root.ink
                live: root.live
                size: Math.min(parent.width, parent.height)
            }
        }
    }

    Component {
        id: large

        Item {
            Dial {
                anchors.centerIn: parent
                ink: root.ink
                live: root.live
                size: Math.min(parent.width, parent.height) - 32
                numerals: true
                minuteTicks: true
                dateWindow: true
            }
        }
    }
}
