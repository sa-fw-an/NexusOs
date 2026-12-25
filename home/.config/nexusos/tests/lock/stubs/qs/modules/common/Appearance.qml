pragma Singleton
import QtQuick
QtObject {
    property bool reduceMotion: false
    property var colors: ({ colLayer0: "black" })
    property Component colorAnimation: Component { ColorAnimation { duration: 200 } } // the real kind: it cannot move a number
    property Component numberAnimation: Component { NumberAnimation { duration: 200 } }
    property var animation: ({ motion: { scaled: ms => ms }, elementMoveFast: { colorAnimation: colorAnimation, numberAnimation: numberAnimation } })
}
