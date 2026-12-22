import QtQuick

// Places a child on a circle around a centre point (the clock's date-bubble placement).
Item {
    property real cx: 0
    property real cy: 0
    property real radius: 100
    property real angle: 0 // degrees, 0 = right, 90 = down
    default property alias content: holder.data
    x: cx + radius * Math.cos(angle * Math.PI / 180) - width / 2
    y: cy + radius * Math.sin(angle * Math.PI / 180) - height / 2
    width: holder.childrenRect.width
    height: holder.childrenRect.height
    Item { id: holder }
}
