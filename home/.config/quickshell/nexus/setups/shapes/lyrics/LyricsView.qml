// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/common/widgets/Lyrics.qml
import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets

import "../faces"

Item {
    id: root
    property bool live: true
    property color textColor: Appearance.colors.colOnPrimaryContainer
    property color activeColor: Appearance.colors.colPrimary
    property color shapeColor: Appearance.colors.colPrimary
    property color onShapeColor: Appearance.colors.colOnPrimary
    property int align: Text.AlignHCenter
    property real fontScale: 1
    clip: true

    Uses { service: Lyrics; active: root.live }

    Column {
        id: rows
        visible: Lyrics.status === "ok"
        width: parent.width
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.height >= 260 ? 11 : root.height >= 200 ? 7 : 4
        Repeater {
            model: 7
            StyledText {
                id: line
                required property int index
                readonly property int away: Math.abs(index - Lyrics.before)
                visible: away < 2 || root.height >= (away < 3 ? 90 : 150) * line.larger // two lines less in a low box, four with large text
                readonly property real larger: Math.max(1, Math.min(1.25, Appearance.fontScale))
                width: rows.width
                horizontalAlignment: root.align
                elide: Text.ElideRight
                shouldUseNumberFont: false
                text: Lyrics.lineAt(index)
                font.pixelSize: Appearance.cardPx((away === 0 ? 17 : away === 1 ? 15 : 13) * root.fontScale)
                font.weight: away === 0 ? Font.DemiBold : Font.Normal
                color: away === 0 ? root.activeColor : root.textColor
                opacity: [1, 0.7, 0.45, 0.25][away]
                transform: Translate { id: shift }
                onTextChanged: if (root.live && !Appearance.reduceMotion) slide.restart()
                NumberAnimation { id: slide; target: shift; property: "y"; from: 24 * root.fontScale; to: 0; duration: 420; easing.type: Easing.OutBack }
            }
        }
    }

    Column { // no lines: say so
        visible: Lyrics.status !== "ok"
        anchors.centerIn: parent
        width: parent.width
        spacing: 10
        MaterialLoadingIndicator {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: Lyrics.status === "loading"
            loading: visible && root.live
            implicitSize: 52
            color: root.shapeColor
        }
        MaterialShapeWrappedMaterialSymbol {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: Lyrics.status !== "loading"
            shape: MaterialShape.Shape.Cookie9Sided
            color: Qt.alpha(root.textColor, 0.12)
            colSymbol: root.textColor
            text: Lyrics.status === "missing" ? "lyrics" : "music_off"
            iconSize: 24
            padding: 14
        }
        StyledText {
            width: parent.width
            visible: root.height >= 120
            horizontalAlignment: root.align === Text.AlignLeft ? Text.AlignHCenter : root.align
            elide: Text.ElideRight
            color: root.textColor
            opacity: 0.75
            text: Lyrics.status === "loading" ? Translation.tr("Looking for the lyrics") : Lyrics.status === "missing" ? Translation.tr("No lyrics for this song") : Translation.tr("Nothing is playing")
        }
    }
}
