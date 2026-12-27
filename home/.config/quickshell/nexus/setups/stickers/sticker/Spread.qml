// From impasto (github.com/andreumassanet/impasto), desktop/faces/sticker/Spread.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"

// One object and what it says: the object alone (s), with its words beside it (m) or under it (l).
Item {
    id: root

    property string size: "m"
    property bool live: true
    property bool preview: false
    readonly property string family: root.size === "s" ? "2x2" : root.size === "l" ? "4x4" : "4x2"

    property var ink: Theme.stickerInk
    property string seed: ""

    property string line: ""
    property string reading: ""
    property string note: ""
    property color hue: root.ink.accent
    property bool filled: false

    default property alias object: objectBox.data
    property alias extra: extraBox.data

    readonly property bool square: root.family === "2x2"
    readonly property bool large: root.family === "4x4"
    readonly property real side: Math.min(root.width, root.height)
    readonly property real objectSide: root.side * (root.large ? (root.filled ? 0.54 : 0.66) : 0.96)

    Item {
        id: objectBox
        width: root.objectSide
        height: root.objectSide
        x: root.square || root.large ? (root.width - width) / 2 : (root.height - height) / 2
        y: root.large ? root.side * 0.03 : (root.height - height) / 2 - (root.square && root.line !== "" ? root.side * 0.04 : 0)
    }

    Tag {
        visible: root.square && root.line !== ""
        seed: root.seed + "line"
        hue: root.ink.paper
        reading: root.line
        size: 0.8
        room: root.width * 0.8
        x: root.width - width - root.side * 0.02
        y: root.height - height - root.side * 0.01
    }

    Item {
        id: words
        visible: !root.square
        x: root.large ? root.width * 0.06 : objectBox.x + objectBox.width + root.side * 0.02
        y: root.large ? objectBox.y + objectBox.height - root.side * 0.05 : 0
        width: root.large ? root.width * 0.88 : root.width - x - root.side * 0.03
        height: root.height - y

        Tag {
            id: tag
            seed: root.seed + "tag"
            hue: root.hue
            reading: root.reading
            note: root.note
            size: root.large ? (root.filled ? 1.15 : 1.3) : 1
            room: words.width
            x: root.large ? (words.width - width) / 2 : 0
            y: root.large ? 0 : root.filled ? words.height * 0.06 : (words.height - height) / 2
        }

        Item {
            id: extraBox
            x: root.large ? 0 : root.side * 0.03
            y: tag.y + tag.height + root.side * 0.03
            width: words.width - x
            height: Math.max(0, words.height - y - root.side * 0.04)
        }
    }
}
