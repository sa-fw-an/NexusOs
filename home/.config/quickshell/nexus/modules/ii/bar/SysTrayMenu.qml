pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.menu
import qs.modules.common.motion
import qs.services.perfcount
import QtQuick
import QtQuick.Controls
import Quickshell

PopupWindow {
    id: root
    required property QsMenuHandle trayItemMenuHandle
    property string trayItemId: ""
    property real popupBackgroundMargin: 0

    signal menuClosed
    signal menuOpened(qsWindow: var) // Correct type is QsWindow, but QML does not like that

    FrameTap { name: "menu" } // perfProbe frame counter
    color: "transparent"
    property real padding: Appearance.sizes.elevationMargin

    implicitHeight: {
        let result = 0;
        for (let child of stackView.children) {
            result = Math.max(child.implicitHeight, result);
        }
        return result + popupBackground.padding * 2 + root.padding * 2;
    }
    implicitWidth: {
        let result = 0;
        for (let child of stackView.children) {
            result = Math.max(child.implicitWidth, result);
        }
        return result + popupBackground.padding * 2 + root.padding * 2;
    }

    function open() {
        root.visible = true;
        root.menuOpened(root);
    }

    function close() {
        root.visible = false;
        while (stackView.depth > 1)
            stackView.pop();
        root.menuClosed();
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.BackButton | Qt.RightButton
        onPressed: event => {
            if ((event.button === Qt.BackButton || event.button === Qt.RightButton) && stackView.depth > 1)
                stackView.pop();
        }

        MenuSurface {
            id: popupBackground
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: Config.options.bar.vertical ? parent.verticalCenter : undefined
                top: Config.options.bar.vertical ? undefined : Config.options.bar.bottom ? undefined : parent.top
                bottom: Config.options.bar.vertical ? undefined : Config.options.bar.bottom ? parent.bottom : undefined
                margins: root.padding
            }

            opacity: 0
            scale: Appearance.reduceMotion ? 1 : 0.94 // grows from the edge that faces its icon
            transformOrigin: Config.options.bar.vertical ? (Config.options.bar.bottom ? Item.Right : Item.Left) : Config.options.bar.bottom ? Item.Bottom : Item.Top
            Component.onCompleted: { opacity = 1; scale = 1; }
            implicitWidth: stackView.implicitWidth + popupBackground.padding * 2
            implicitHeight: stackView.implicitHeight + popupBackground.padding * 2

            Behavior on opacity { Anim { type: Anim.FastEffects; baseDuration: 150 } }
            Behavior on scale { Anim { type: Anim.EmphasizedDecel; baseDuration: 180 } }

            StackView {
                id: stackView
                anchors {
                    fill: parent
                    margins: popupBackground.padding
                }
                pushEnter: NoAnim {}
                pushExit: NoAnim {}
                popEnter: NoAnim {}
                popExit: NoAnim {}

                implicitWidth: currentItem.implicitWidth
                implicitHeight: currentItem.implicitHeight

                initialItem: SubMenu {
                    handle: root.trayItemMenuHandle
                }
            }
        }
    }

    component NoAnim: Transition {
        NumberAnimation {
            duration: 0
        }
    }

    component SubMenu: MenuColumn {
        id: submenu
        required property QsMenuHandle handle
        property bool isSubMenu: false
        focus: true
        Keys.onEscapePressed: root.close()
        Keys.onLeftPressed: if (submenu.isSubMenu) stackView.pop()
        Keys.onRightPressed: if (submenu.current?.submenu) submenu.activateCurrent()
        StackView.onRemoved: destroy()

        QsMenuOpener {
            id: menuOpener
            menu: submenu.handle
        }

        MenuRow {
            shown: submenu.isSubMenu
            icon: "chevron_left"
            text: Translation.tr("Back")
            onActivated: stackView.pop()
        }
        MenuRow {
            id: pinEntry
            shown: !submenu.isSubMenu && root.trayItemId.length > 0
            icon: "push_pin"
            text: TrayService.isPinned(root.trayItemId) ? Translation.tr("Unpin") : Translation.tr("Pin")
            onActivated: TrayService.togglePin(root.trayItemId)
        }
        MenuRow {
            separator: true
            shown: (pinEntry.shown || submenu.isSubMenu) && menuOpener.children.values.length > 0
        }

        Repeater {
            model: menuOpener.children
            delegate: SysTrayMenuEntry {
                required property QsMenuEntry modelData
                menuEntry: modelData
                onDismiss: root.close()
                onOpenSubmenu: handle => stackView.push(subMenuComponent.createObject(null, { handle: handle, isSubMenu: true }))
            }
        }
    }

    Component {
        id: subMenuComponent
        SubMenu {}
    }
}
