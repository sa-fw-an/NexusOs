// From impasto (github.com/andreumassanet/impasto), desktop/faces/sticker/Dot.qml. GPL-3.0.
import QtQuick

import "../theme"

Cut {
    id: root

    property string glyph: ""
    property color hue: Theme.accent
    property bool live: true

    signal clicked()

    Tone { id: tone; hue: root.hue }

    shape: "circle"
    fill: tone.fill
    lean: Theme.stickerLean * 0.6

    Text {
        anchors.centerIn: parent
        text: root.glyph
        font.family: Theme.fontMono
        font.pixelSize: Math.round(root.side * 0.4)
        color: tone.deep
    }

    HoverHandler {
        enabled: root.live
        cursorShape: Qt.PointingHandCursor
    }

    TapHandler {
        enabled: root.live
        gesturePolicy: TapHandler.ReleaseWithinBounds
        onTapped: root.clicked()
    }
}
