pragma ComponentBehavior: Bound

import QtQuick

// provider rail: mouse switching between providers (keyboard: prefixes, Backspace goes back)
Item {
    id: rail
    required property var spot
    z: 5
    y: rail.spot.fieldHeight + 1
    width: rail.spot.railW
    opacity: rail.spot.railShown ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { enabled: rail.spot.animateHeight; Anim { type: Anim.DefaultEffects } }
    Column {
        x: Math.round((rail.spot.railW - 40) / 2)
        y: 10
        spacing: 4
        Repeater {
            model: rail.spot.railItems
            delegate: Rectangle {
                id: tile
                required property var modelData
                required property int index
                readonly property bool active: modelData.m === "" ? rail.spot.homeMode : modelData.m === "apps" ? rail.spot.appsMode : rail.spot.mode === modelData.m
                // Settings nav row: 38 px, radius verysmall, selected colSelected, hover colLayer1Hover
                Accessible.role: Accessible.PageTab
                Accessible.name: modelData.label
                Accessible.selectable: true
                Accessible.selected: active
                Accessible.onPressAction: rail.spot.railSelect(modelData.m)
                width: 40; height: 38
                radius: Tokens.radius.verysmall
                color: active ? rail.spot.cSel : tileArea.pressed ? Tokens.colLayer1Active : tileArea.containsMouse ? Tokens.colLayer1Hover : "transparent"
                Behavior on color { CAnim { baseDuration: Tokens.motion.fastEffects } }
                Text {
                    anchors.centerIn: parent
                    text: tile.modelData.glyph
                    font.family: Tokens.font.icon
                    font.pixelSize: Tokens.iconSize.normal
                    font.variableAxes: ({ "FILL": tile.active ? 1 : 0 })
                    renderType: Text.NativeRendering   // the curve renderer breaks filled glyphs (as nexus MaterialSymbol)
                    color: tile.active ? rail.spot.cSelText : Tokens.colOnLayer1
                }
                MouseArea {
                    id: tileArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: rail.spot.railSelect(tile.modelData.m)
                    property bool rested: false     // the desktop's one delay for tooltips (nexus Appearance.tooltips)
                    onContainsMouseChanged: rested = false
                    Timer { interval: 400; running: tileArea.containsMouse && !tileArea.rested; onTriggered: tileArea.rested = true }
                }
                // label bubble
                Rectangle {
                    visible: tileArea.rested
                    x: parent.width + 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: tipText.implicitWidth + 16
                    height: Tokens.size.control - 8
                    radius: Tokens.radius.unsharpenmore
                    z: 60
                    color: Tokens.m3surfaceContainerHigh
                    border.width: 1
                    border.color: Tokens.colHairline
                    Text {
                        id: tipText
                        anchors.centerIn: parent
                        text: tile.modelData.label + "   Ctrl " + (tile.index + 1)
                        font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie; font.weight: Font.Medium
                        color: rail.spot.cText
                    }
                }
            }
        }
    }
}
