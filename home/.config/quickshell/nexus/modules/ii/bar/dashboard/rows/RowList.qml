import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// A list of TabRows over the whole card that ends on a whole row; the rest scrolls.
StyledListView {
    readonly property real pitch: Appearance.room(48) + spacing
    width: parent?.width ?? 0
    height: Math.max(1, Math.floor(((parent?.height ?? 0) + spacing) / pitch)) * pitch - spacing
    clip: true
}
