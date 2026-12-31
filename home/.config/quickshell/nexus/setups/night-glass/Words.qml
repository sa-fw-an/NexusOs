import QtQuick

Text {
    horizontalAlignment: Text.AlignLeft // Hebrew stays beside its icon, too
    property real size: 14
    property bool figures: false
    color: Look.ink
    font.family: figures ? Look.numbers : Look.font
    font.pixelSize: Look.px(size)
    elide: Text.ElideRight
    textFormat: Text.PlainText
    renderType: Text.QtRendering
}
