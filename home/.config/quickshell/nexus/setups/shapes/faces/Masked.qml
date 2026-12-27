import QtQuick
import qs.modules.common.effects

// Its content, cut to the outline of `mask`
Item {
    id: root
    default property alias content: inside.data
    required property Item mask
    Item { id: inside; anchors.fill: parent; layer.enabled: true; layer.smooth: true; visible: false }
    OpacityMask { anchors.fill: parent; source: inside; maskSource: root.mask }
}
