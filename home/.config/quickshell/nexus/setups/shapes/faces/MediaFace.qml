// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/ii/background/widgets/media/MediaWidget.qml
import QtQuick
import qs.modules.common
import "../lyrics"

// s: cover and buttons, m: the same with more room, l: with the lyrics below
Card {
    id: root
    property string size: "m"
    property bool live: true
    property bool preview: false
    readonly property real head: root.size === "l" ? 136 : root.height

    Cover {
        id: cover
        live: root.live
        width: root.head
        height: root.head
        topLeft: root.radius
        bottomLeft: root.size === "l" ? 0 : root.radius
    }
    Song {
        compact: root.size === "s"
        anchors { left: cover.right; right: parent.right; top: parent.top; leftMargin: 16; rightMargin: 14; topMargin: root.size === "s" ? 16 : 14 }
        height: root.head - 28
    }
    Rectangle {
        visible: root.size === "l"
        x: 24
        y: root.head
        width: parent.width - 48
        height: 1
        opacity: 0.18
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 0.2; color: Appearance.colors.colOnPrimaryContainer }
            GradientStop { position: 0.8; color: Appearance.colors.colOnPrimaryContainer }
            GradientStop { position: 1; color: "transparent" }
        }
    }
    Loader {
        active: root.size === "l"
        anchors { fill: parent; topMargin: root.head + 12; bottomMargin: 16; leftMargin: 20; rightMargin: 20 }
        sourceComponent: LyricsView { live: root.live && !root.preview }
    }
}
