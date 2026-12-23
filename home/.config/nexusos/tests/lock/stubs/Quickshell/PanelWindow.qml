import QtQuick
Item { property var screen; property int exclusionMode; property var mask; property color color; component A: QtObject { property bool top; property bool bottom; property bool left; property bool right } property A edges: A {} }
