pragma Singleton
import QtQuick
QtObject {
    property bool reduceMotion: false
    property var colors: ({ colLayer0: "black" })
    property var animation: ({ motion: { scaled: ms => ms } })
}
