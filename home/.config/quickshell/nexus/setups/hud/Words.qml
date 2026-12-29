import QtQuick
import qs.modules.common
import qs.modules.common.motion

Text {
    color: Appearance.m3colors.m3onSurface
    font.family: Appearance.font.family.main
    font.pixelSize: Appearance.cardPx(16)
    elide: Text.ElideRight
    textFormat: Text.PlainText
    renderType: Text.NativeRendering
    Behavior on color { CAnim {} }
}
