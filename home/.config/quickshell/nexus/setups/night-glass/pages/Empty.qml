import QtQuick
import ".."

Column {
    property string icon: ""
    property string title: ""
    property string note: ""
    spacing: 6
    Icon { anchors.horizontalCenter: parent.horizontalCenter; text: parent.icon; size: 30; color: Look.third }
    Item { width: 1; height: 4 }
    Words { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: parent.title; size: 15; font.weight: Font.DemiBold }
    Words { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: parent.note; visible: text !== ""; size: 13; color: Look.second; wrapMode: Text.Wrap }
}
