pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import qs.modules.common.effects
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import qs.modules.common.functions

MouseArea {
    id: root
    required property SystemTrayItem item

    signal menuOpened(qsWindow: var)
    signal menuClosed()

    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    // StatusNotifierItem spec; Waybar / DMS tray: middle click = SecondaryActivate, the wheel
    // scrolls the item, and a menu-only item (ItemIsMenu) opens its menu on a left click instead of a no-op
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
    implicitWidth: 20
    implicitHeight: 20
    // the hover box is 28 px (HoverLayer margins -4) but only the 20 px icon took clicks; the whole box
    // is the hit target now (WCAG 2.5.8: 24 px minimum), and the item names itself for AT-SPI / Orca
    containmentMask: Item { x: -4; y: -4; width: root.width + 8; height: root.height + 8 }
    Accessible.role: Accessible.Button
    Accessible.name: root.item?.tooltipTitle || root.item?.title || root.item?.id || ""
    Accessible.onPressAction: { if (root.item?.onlyMenu && root.item.hasMenu) menu.open(); else root.item?.activate(); }
    property real wheelAcc: 0
    onWheel: (wheel) => {
        const horiz = Math.abs(wheel.angleDelta.x) > Math.abs(wheel.angleDelta.y);
        root.wheelAcc += horiz ? wheel.angleDelta.x : wheel.angleDelta.y;
        const steps = Math.trunc(root.wheelAcc / 120);
        if (steps !== 0) { root.wheelAcc -= steps * 120; root.item.scroll(steps, horiz); }
        wheel.accepted = true;
    }
    HoverLayer { // the bar's shared hover / press layer, a small box, not a circle
        anchors.margins: -4
        radius: Appearance.rounding.small
        hovered: root.containsMouse
        pressed: root.pressed
    }
    property bool menuWasOpen: false // a press beside the menu can close it before the click comes
    onPressed: root.menuWasOpen = menu.active
    onClicked: (event) => {
        switch (event.button) {
        case Qt.MiddleButton:
            item.secondaryActivate();
            break;
        case Qt.LeftButton:
            if (!(item.onlyMenu && item.hasMenu)) { item.activate(); break; }
            // menu-only item: fall through to the menu
        case Qt.RightButton:
            if (!item.hasMenu) break;
            if (menu.active) menu.item?.close();
            else if (!root.menuWasOpen) menu.open();
            break;
        }
    }
    onEntered: {
        tooltip.text = TrayService.getTooltipForItem(root.item);
    }

    Loader {
        id: menu
        function open() {
            menu.active = true;
        }
        active: false
        sourceComponent: SysTrayMenu {
            Component.onCompleted: this.open();
            trayItemMenuHandle: root.item.menu
            trayItemId: root.item.id
            anchor {
                window: root.QsWindow.window
                item: root
                gravity: Config.options.bar.vertical
                    ? (Config.options.bar.bottom ? Edges.Left : Edges.Right)
                    : (Config.options.bar.bottom ? Edges.Top : Edges.Bottom)
                edges: Config.options.bar.vertical
                    ? (Config.options.bar.bottom ? Edges.Left : Edges.Right)
                    : (Config.options.bar.bottom ? Edges.Top : Edges.Bottom)
            }
            onMenuOpened: (window) => root.menuOpened(window);
            onMenuClosed: {
                root.menuClosed();
                menu.active = false;
            }
        }
    }

    IconImage {
        id: trayIcon
        visible: !Config.options.tray.monochromeIcons
        source: root.item.icon
        anchors.centerIn: parent
        width: parent.width
        height: parent.height
    }

    Loader {
        active: Config.options.tray.monochromeIcons
        anchors.fill: trayIcon
        sourceComponent: Item {
            Desaturate {
                id: desaturatedIcon
                visible: false // There's already color overlay
                anchors.fill: parent
                source: trayIcon
                desaturation: 0.8 // 1.0 means fully grayscale
            }
            ColorOverlay {
                anchors.fill: desaturatedIcon
                source: desaturatedIcon
                color: ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.9)
            }
        }
    }

    PopupToolTip {
        id: tooltip
        extraVisibleCondition: root.containsMouse
        alternativeVisibleCondition: extraVisibleCondition
        anchorEdges: Config.options.bar.vertical ? (Config.options.bar.bottom ? Edges.Left : Edges.Right) : Config.options.bar.bottom ? Edges.Top : Edges.Bottom
    }

}
