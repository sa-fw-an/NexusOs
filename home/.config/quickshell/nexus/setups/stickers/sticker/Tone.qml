// From impasto (github.com/andreumassanet/impasto), desktop/faces/sticker/Tone.qml. GPL-3.0.
import QtQuick

import "../theme"

QtObject {
    id: root

    property color hue: Theme.accent

    function mix(from: color, to: color, share: real): color {
        return Qt.rgba(from.r + (to.r - from.r) * share, from.g + (to.g - from.g) * share,
                       from.b + (to.b - from.b) * share, 1)
    }

    readonly property color fill: root.mix(root.hue, Theme.stickerPaper, Theme.stickerWash)
    readonly property color deep: root.mix(root.hue, Theme.island, Theme.stickerDeep)
    readonly property color track: Qt.rgba(root.deep.r, root.deep.g, root.deep.b, 0.14)
}
