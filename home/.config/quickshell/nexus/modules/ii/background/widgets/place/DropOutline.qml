import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Where the widget lands when it is dropped now (session.to is what the drop saves).
Rectangle {
    id: box
    required property var session
    property bool shown: false
    readonly property var to: shown ? session.to : null
    visible: to !== null
    x: to?.x ?? 0; y: to?.y ?? 0
    width: to?.w ?? 0; height: to?.h ?? 0
    readonly property bool frameOnly: session.mode === "keys" || session.mode === "size" // the widget itself is there: a frame above it (below it, a smaller size would be hidden)
    z: frameOnly ? 5 : 0
    color: frameOnly ? "transparent" : Qt.alpha(Appearance.colors.colPrimary, 0.22)
    border.width: 2
    border.color: Appearance.colors.colPrimary
    Rectangle { // a dark line around it, so it shows on any wallpaper
        anchors { fill: parent; margins: -1 }
        radius: box.radius > 0 ? box.radius + 1 : 0
        color: "transparent"
        border.width: 1
        border.color: Qt.rgba(0, 0, 0, 0.45)
    }
    StyledText {
        visible: box.session.mode === "size"
        anchors { right: parent.right; bottom: parent.bottom; margins: 24 }
        text: ({ s: Translation.tr("Small"), m: Translation.tr("Medium"), l: Translation.tr("Large") })[box.session.size] ?? ""
        color: Appearance.colors.colPrimary
    }
}
