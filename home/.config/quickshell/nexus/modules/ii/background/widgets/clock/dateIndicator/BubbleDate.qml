pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

Item {
    id: root
    property bool isMonth: false
    property real targetSize: 0
    property alias text: bubbleText.text

    // the second bubble names the weekday (a bare month number next to the day read as a time)
    text: Qt.locale().toString(DateTime.clock.date, root.isMonth ? "ddd" : "d")

    MaterialShape {
        id: bubble
        z: 5
        // sides: root.isMonth ? 1 : 4
        shape: root.isMonth ? MaterialShape.Shape.Pill : MaterialShape.Shape.Pentagon
        anchors.centerIn: parent
        color: root.isMonth ? Appearance.colors.colSecondaryContainer : Appearance.colors.colTertiaryContainer
        implicitSize: targetSize
    }

    StyledText {
        id: bubbleText
        z: 6
        anchors.centerIn: parent
        leftPadding: font.letterSpacing
        color: root.isMonth ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnTertiaryContainer
        font {
            family: Appearance.font.family.expressive
            pixelSize: root.isMonth ? 19 : 30
            weight: Font.Black
            letterSpacing: root.isMonth ? 0 : Appearance.font.digitSpacing(30)
        }
    }
}