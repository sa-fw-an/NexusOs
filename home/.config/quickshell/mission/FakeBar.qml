pragma ComponentBehavior: Bound

import QtQuick

// the hyprbars title bar as drawn by Hyprland (the real bar is a decoration, not part of the capture).
// Same spec as ~/.config/hypr/custom/termbar.lua: bar_height (read live), Google Sans Flex 17 px medium
// title on the left after bar_padding 12, Material Symbols "open_in_full" ("close_fullscreen" while maximised) + "close" in 34 px slots on
// the right (bar_button_padding 8), NEXUS_BAR colours.
Rectangle {
    id: fb
    required property var mission
    property string title: ""
    property bool big: false       // maximised
    height: fb.mission.barH
    color: fb.mission.colBar
    Text {
        anchors.left: parent.left; anchors.leftMargin: 12
        anchors.right: fbButtons.left; anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        text: fb.title
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: fb.mission.colBarText
        font.family: Tokens.font.title; font.pixelSize: Tokens.pixelSize.large; font.weight: Font.Medium
    }
    Row {
        id: fbButtons
        anchors.right: parent.right; anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
        Repeater {
            model: ["remove", fb.big ? "close_fullscreen" : "open_in_full", "close"]   // termbar.lua: minimize, maximize, close
            Item {
                required property string modelData
                width: 34; height: 34
                Text {
                    anchors.centerIn: parent
                    text: parent.modelData
                    color: fb.mission.colBarIcon
                    font.family: Tokens.font.icon; font.pixelSize: 17
                }
            }
        }
    }
}
