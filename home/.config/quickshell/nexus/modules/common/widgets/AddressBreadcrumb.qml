import QtQuick
import qs.modules.common
import qs.modules.common.widgets

ListView {
    id: root
    required property var directory
    property var breadcrumbDirectory: ""
    Component.onCompleted: breadcrumbDirectory = directory;
    onDirectoryChanged: {
        Qt.callLater(root.showCurrent);
        const inside = directory.replace(/\/*$/, "/");
        if (`${breadcrumbDirectory}/`.startsWith(inside)) return;
        breadcrumbDirectory = directory
    }
    onWidthChanged: Qt.callLater(root.showCurrent)
    readonly property var names: breadcrumbDirectory === "/" ? [""] : breadcrumbDirectory.split("/")
    readonly property int current: directory.trim() === "/" ? 0 : directory.split("/").length - 1
    function showCurrent(): void { root.positionViewAtIndex(root.current, ListView.Contain); }

    signal navigateToDirectory(string path)

    orientation: ListView.Horizontal
    clip: true
    spacing: Appearance.spacing.xxs

    model: root.names
    delegate: SelectionGroupButton {
        id: folderButton
        required property var modelData
        required property int index
        buttonText: index === 0 ? "/" : modelData
        toggled: index === root.current
        leftmost: index === 0
        rightmost: index === root.names.length - 1

        onClicked: {
            root.navigateToDirectory(root.names.slice(0, index + 1).join("/") || "/")
        }
    }
}
