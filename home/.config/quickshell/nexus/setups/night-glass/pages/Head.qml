import QtQuick
import ".."

// A page's name, how many things it holds, and its keys at the right.
Item {
    property string title: ""
    property int count: 0
    default property alias keys: row.data
    width: parent?.width ?? 0
    height: 34
    Words { id: name; anchors.verticalCenter: parent.verticalCenter; text: parent.title; size: 20; width: Math.min(implicitWidth, parent.width - row.width - 40) }
    Words { visible: parent.count > 0; anchors { left: name.right; leftMargin: 8; baseline: name.baseline } text: parent.count; size: 13; figures: true; color: Look.third }
    Row { id: row; anchors { right: parent.right; verticalCenter: parent.verticalCenter } spacing: 2 }
}
