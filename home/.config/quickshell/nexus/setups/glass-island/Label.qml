// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/widgets/FaceText.qml).
import QtQuick

Text {
    required property Look look
    property real size: 13
    color: look.ink
    font.family: look.font
    font.pixelSize: look.px(size)
    font.weight: Font.Medium
    font.features: ({ "tnum": 1 })
    elide: Text.ElideRight
    maximumLineCount: 1
    textFormat: Text.PlainText
    renderType: Text.NativeRendering
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignLeft // Hebrew stays beside its icon, too
}
