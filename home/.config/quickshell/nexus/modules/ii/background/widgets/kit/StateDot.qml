import QtQuick

// Small state dot: "good" | "warn" | "bad" | "off". Ink skin: a hard square.
Rectangle {
    id: dot
    property string level: "off"
    property string skin: "cookie"
    property color line: Kit.ink          // square dot: its outline (paper on the ink title strip)
    implicitWidth: skin === "ink" ? 8 : 7
    implicitHeight: implicitWidth
    radius: skin === "ink" ? 0 : width / 2
    border.width: skin === "ink" ? 1 : 0
    border.color: line
    color: (skin === "ink" && level === "off") ? "transparent" : Kit.stateColor(level)
    Behavior on color { ColorAnimation { duration: Kit.med; easing.type: Easing.OutCubic } }
}
