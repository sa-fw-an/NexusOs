import QtQuick
import qs.modules.common.widgets

MaterialSymbol {
    required property Look look
    property real size: 18
    iconSize: look?.px(size) ?? size
    color: look?.ink ?? "transparent"
}
