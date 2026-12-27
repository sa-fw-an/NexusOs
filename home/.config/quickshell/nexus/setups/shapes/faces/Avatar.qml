// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/common/widgets/UserAvatar.qml
import QtQuick
import qs.modules.common
import qs.modules.common.widgets

Item {
    id: root
    property real radius: width / 2
    property real border: 0
    property color borderColor: Appearance.colors.colLayer1Base
    Rectangle { anchors.fill: parent; radius: root.radius; color: root.borderColor; visible: root.border > 0 }
    Rectangle {
        id: outline
        anchors { fill: parent; margins: root.border }
        radius: Math.max(0, root.radius - root.border)
        color: Appearance.colors.colPrimary
        layer.enabled: true
    }
    StyledText {
        anchors.centerIn: parent
        visible: picture.status !== Image.Ready
        text: Account.initial
        shouldUseNumberFont: false
        font.pixelSize: root.height * 0.42
        font.weight: Font.Bold
        color: Appearance.colors.colOnPrimary
    }
    Masked {
        anchors.fill: outline
        visible: picture.status === Image.Ready
        mask: outline
        Image { id: picture; anchors.fill: parent; source: Account.picture; sourceSize: Qt.size(root.width * 2, root.height * 2); fillMode: Image.PreserveAspectCrop; asynchronous: true }
    }
}
