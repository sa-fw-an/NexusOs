pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common.menu
import qs.modules.ii.bar
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray

// The menu of a tray app; a submenu takes its place, with a way back.
Column {
    id: root
    property SystemTrayItem item: null
    property var path: []
    signal done()
    onItemChanged: root.path = []
    spacing: 6

    StyledText {
        width: rows.width
        leftPadding: 8
        elide: Text.ElideRight
        text: root.item?.title || root.item?.id || ""
        font.pixelSize: Appearance.px(15)
        font.weight: Font.Medium
        color: Appearance.m3colors.m3onSurface
    }
    MenuColumn {
        id: rows
        width: implicitWidth
        height: implicitHeight
        QsMenuOpener { id: opener; menu: root.path.length > 0 ? root.path[root.path.length - 1] : root.item?.menu ?? null }
        MenuRow { shown: root.path.length > 0; icon: Translation.rightToLeft ? "chevron_right" : "chevron_left"; text: Translation.tr("Back"); onActivated: root.path = root.path.slice(0, -1) }
        Repeater {
            model: opener.children
            SysTrayMenuEntry {
                required property QsMenuEntry modelData
                menuEntry: modelData
                onDismiss: root.done()
                onOpenSubmenu: handle => root.path = root.path.concat([handle])
            }
        }
    }
}
