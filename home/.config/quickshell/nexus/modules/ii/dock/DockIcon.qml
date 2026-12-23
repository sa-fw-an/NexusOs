import QtQuick
import qs.modules.common
import qs.modules.common.widgets

/**
 * A dock icon that stays sharp at every size: at rest it is rasterised at exactly its displayed size,
 * while magnified it switches to a copy rasterised at the maximum magnified size (no upscaling).
 */
Item {
    id: root
    required property string source
    property real restSize: 56   // displayed size when not magnified
    property real maxSize: 90    // largest displayed size while magnified
    property bool dark: true
    property string symbol: "apps"       // drawn when the icon theme has nothing at all for this item
    property bool symbolWanted: true     // false while the icon list is still being read

    readonly property bool atRest: Math.abs(width - restSize) < 0.5

    MaterialSymbol {
        visible: root.source === "" && root.symbolWanted
        anchors.centerIn: parent
        text: root.symbol
        iconSize: Math.round(root.width * 0.62)
        color: Appearance.colors.colOnLayer0
    }

    Item {
        anchors.fill: parent

        Image {
            anchors.fill: parent
            visible: root.atRest
            source: root.source
            sourceSize: Qt.size(Math.round(root.restSize), Math.round(root.restSize))
            smooth: true
            asynchronous: false
        }
        Image {
            anchors.fill: parent
            visible: !root.atRest
            source: root.source
            sourceSize: Qt.size(Math.ceil(root.maxSize), Math.ceil(root.maxSize))
            smooth: true
            mipmap: true
            asynchronous: false
        }
    }
}
