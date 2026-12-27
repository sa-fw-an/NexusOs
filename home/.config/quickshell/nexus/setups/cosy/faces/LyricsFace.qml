import QtQuick
import qs.modules.common
import "../../shapes/faces"
import "../../shapes/lyrics"

// The lyrics of the song on a card
Card {
    id: root
    property string size: "m"
    property bool live: true
    property bool preview: false
    LyricsView { anchors { fill: parent; margins: 14 } live: root.live && !root.preview; fontScale: root.size === "m" ? 0.9 : 1 }
}
