import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls

Item {
    id: root
    required property string text
    property string keys: "" // the shortcut, behind the text
    property bool shown: false
    property real horizontalPadding: 10
    property real verticalPadding: 5
    property alias font: tooltipTextObject.font
    // a PopupToolTip keeps this without a parent until it opens; its text goes on changing, and an animation nobody sees redraws every window
    readonly property bool inWindow: root.parent !== null
    readonly property real keysRoom: root.keys !== "" ? keysText.implicitWidth + 10 : 0
    implicitWidth: tooltipTextObject.width + root.keysRoom + 2 * root.horizontalPadding
    implicitHeight: tooltipTextObject.implicitHeight + 2 * root.verticalPadding

    Rectangle {
        id: backgroundRectangle
        anchors {
            bottom: root.bottom
            horizontalCenter: root.horizontalCenter
        }
        color: Appearance?.colors.colTooltip ?? "#3C4043"
        radius: Appearance?.rounding.verysmall ?? 7
        opacity: shown ? 1 : 0
        implicitWidth: shown ? (tooltipTextObject.width + root.keysRoom + 2 * root.horizontalPadding) : 0
        implicitHeight: shown ? (tooltipTextObject.implicitHeight + 2 * root.verticalPadding) : 0
        clip: true

        Behavior on implicitWidth {
            enabled: root.inWindow
            animation: Appearance?.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        Behavior on implicitHeight {
            enabled: root.inWindow
            animation: Appearance?.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        Behavior on opacity {
            enabled: root.inWindow
            animation: Appearance?.animation.elementMoveFast.numberAnimation.createObject(this)
        }

        StyledText {
            id: tooltipTextObject
            anchors.centerIn: parent
            anchors.horizontalCenterOffset: -root.keysRoom / 2
            width: Math.min(implicitWidth, 600) // a long name goes on in the next line, not off the screen
            text: root.text
            textFormat: Text.PlainText // names of files, songs and events are never markup
            font.pixelSize: Appearance?.font.pixelSize.smaller ?? 14
            font.hintingPreference: Font.PreferNoHinting // Prevent shaky text
            color: Appearance?.colors.colOnTooltip ?? "#FFFFFF"
            wrapMode: Text.Wrap
        }
        StyledText {
            id: keysText
            anchors.left: tooltipTextObject.right
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            visible: root.keys !== ""
            text: root.keys
            textFormat: Text.PlainText
            font: tooltipTextObject.font
            color: tooltipTextObject.color
            opacity: 0.75
        }
    }   
}

