import QtQuick
import QtQuick.Effects
import qs.modules.common
import qs.modules.common.widgets

/**
 * A dock icon that stays sharp at every size: at rest it is rasterised at exactly its displayed size,
 * while magnified it switches to a copy rasterised at the maximum magnified size (no upscaling).
 * glyph: a symbolic (monochrome) icon, drawn small in the text colour on a quiet rounded tile.
 */
Item {
    id: root
    required property string source
    property bool glyph: false
    property real restSize: 56   // displayed size when not magnified
    property real maxSize: 90    // largest displayed size while magnified
    property bool dark: true
    property string symbol: "apps"       // drawn when the icon theme has nothing at all for this item
    property bool symbolWanted: true     // false while the icon list is still being read

    readonly property bool atRest: Math.abs(width - restSize) < 0.5
    readonly property real frac: glyph ? 0.4 : 1

    Rectangle {
        visible: root.glyph
        anchors.centerIn: parent
        width: Math.round(root.width * 0.84)
        height: width
        radius: width * 0.26
        color: Appearance.m3colors.m3surfaceContainerHighest
        border.width: 1
        border.color: Appearance.colors.colCardBorder
    }

    MaterialSymbol {
        visible: root.source === "" && root.symbolWanted
        anchors.centerIn: parent
        text: root.symbol
        iconSize: Math.round(root.width * 0.62)
        color: Appearance.colors.colOnLayer0
    }

    Item {
        anchors.centerIn: parent
        width: Math.round(root.width * root.frac)
        height: width

        layer.enabled: root.glyph
        layer.effect: MultiEffect {
            colorization: 1
            colorizationColor: Appearance.colors.colOnLayer0
        }

        Image {
            anchors.fill: parent
            visible: root.atRest
            source: root.source
            sourceSize: Qt.size(Math.round(root.restSize * root.frac), Math.round(root.restSize * root.frac))
            smooth: true
            asynchronous: false
        }
        Image {
            anchors.fill: parent
            visible: !root.atRest
            source: root.source
            sourceSize: Qt.size(Math.ceil(root.maxSize * root.frac), Math.ceil(root.maxSize * root.frac))
            smooth: true
            mipmap: true
            asynchronous: false
        }
    }
}
