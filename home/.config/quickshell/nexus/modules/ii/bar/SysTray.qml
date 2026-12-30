import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.motion

Item {
    id: root
    implicitWidth: gridLayout.implicitWidth
    implicitHeight: gridLayout.implicitHeight
    property bool vertical: false
    property bool invertSide: false
    property bool trayOverflowOpen: false
    property bool showSeparator: true
    property bool showOverflowMenu: true
    property var activeMenu: null
    readonly property bool busy: root.trayOverflowOpen || focusGrab.active // a menu or the hidden icons are open

    property bool folded: false // no room in the bar: every icon goes behind the arrow, and that never hides one for good
    property list<var> pinnedItems: root.folded ? [] : TrayService.pinnedItems
    property list<var> unpinnedItems: root.folded ? [...TrayService.pinnedItems, ...TrayService.unpinnedItems] : TrayService.unpinnedItems
    // the length it needs open and folded, whichever it is now
    function lengthOf(icons: int, arrow: bool): real {
        const space = root.vertical ? gridLayout.rowSpacing : gridLayout.columnSpacing;
        const parts = icons + (arrow ? 1 : 0) + (root.showSeparator && icons + (arrow ? 1 : 0) > 0 ? 1 : 0);
        return icons * 20 + (arrow ? (root.vertical ? trayOverflowButton.implicitHeight : trayOverflowButton.implicitWidth) : 0)
            + (root.showSeparator && parts > 0 ? (root.vertical ? separator.implicitHeight : separator.implicitWidth) : 0) + Math.max(0, parts - 1) * space;
    }
    readonly property bool arrowAnyway: root.showOverflowMenu && TrayService.unpinnedItems.length > 0
    readonly property real openWidth: root.lengthOf(TrayService.pinnedItems.length, root.arrowAnyway)
    readonly property real foldedWidth: root.showOverflowMenu ? root.lengthOf(0, TrayService.pinnedItems.length + TrayService.unpinnedItems.length > 0) : openWidth
    onUnpinnedItemsChanged: {
        if (unpinnedItems.length == 0) root.closeOverflowMenu();
    }

    function grabFocus() {
        focusGrab.active = true;
    }

    function setExtraWindowAndGrabFocus(window) {
        if (root.activeMenu && root.activeMenu !== window) {
            if (typeof root.activeMenu.close === "function")
                root.activeMenu.close();
            root.activeMenu = null;
        }
        root.activeMenu = window;
        root.grabFocus();
    }

    function releaseFocus() {
        focusGrab.active = false;
    }

    function closeOverflowMenu() {
        focusGrab.active = false;
    }

    onTrayOverflowOpenChanged: {
        if (root.trayOverflowOpen) {
            root.grabFocus();
        }
    }

    HyprlandFocusGrab {
        id: focusGrab
        active: false
        windows: [trayOverflowLayout.QsWindow?.window, root.activeMenu]
        onCleared: {
            root.trayOverflowOpen = false;
            if (root.activeMenu) {
                root.activeMenu.close();
                root.activeMenu = null;
            }
        }
    }

    GridLayout {
        id: gridLayout
        columns: root.vertical ? 1 : -1
        anchors.fill: parent
        rowSpacing: Appearance.spacing.s
        columnSpacing: Appearance.spacing.l

        RippleButton {
            id: trayOverflowButton
            visible: root.showOverflowMenu && root.unpinnedItems.length > 0
            toggled: root.trayOverflowOpen
            property bool containsMouse: hovered

            PanelPress {
                id: overflowPress
                open: root.trayOverflowOpen
                onShow: root.trayOverflowOpen = true
                onHide: root.trayOverflowOpen = false
            }
            downAction: () => overflowPress.press()
            onClicked: overflowPress.click()
            Accessible.name: Translation.tr("More tray icons")

            Layout.fillHeight: !root.vertical
            Layout.fillWidth: root.vertical
            background.implicitWidth: 24
            background.implicitHeight: 24
            background.anchors.centerIn: this
            colBackgroundToggled: Appearance.colors.colSecondaryContainer
            colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
            colRippleToggled: Appearance.colors.colSecondaryContainerActive

            contentItem: MaterialSymbol {
                anchors.centerIn: parent
                iconSize: Appearance.font.pixelSize.larger
                text: "expand_more"
                horizontalAlignment: Text.AlignHCenter
                color: root.trayOverflowOpen ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer2
                rotation: (root.trayOverflowOpen ? 180 : 0) - (90 * root.vertical) + (180 * root.invertSide)
                Behavior on rotation {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
            }

            StyledPopup {
                id: overflowPopup
                hoverTarget: trayOverflowButton
                hoverOpens: false
                pinnedOpen: root.trayOverflowOpen && root.unpinnedItems.length > 0
                onOverlayUpChanged: if (overlayUp) root.trayOverflowOpen = false

                GridLayout {
                    id: trayOverflowLayout
                    anchors.centerIn: parent
                    columns: Math.ceil(Math.sqrt(root.unpinnedItems.length))
                    columnSpacing: Appearance.spacing.s
                    rowSpacing: Appearance.spacing.s

                    Repeater {
                        model: root.unpinnedItems

                        delegate: SysTrayItem {
                            required property SystemTrayItem modelData
                            item: modelData
                            Layout.fillHeight: !root.vertical
                            Layout.fillWidth: root.vertical
                            onMenuClosed: root.releaseFocus();
                            onMenuOpened: (qsWindow) => root.setExtraWindowAndGrabFocus(qsWindow);
                        }
                    }
                }
            }
        }

        Repeater {
            model: ScriptModel {
                values: root.pinnedItems
            }

            delegate: SysTrayItem {
                id: pinnedItem
                required property SystemTrayItem modelData
                item: modelData
                Layout.fillHeight: !root.vertical
                Layout.fillWidth: root.vertical
                // caelestia modules/bar/components/Tray.qml: add = scale 0 -> 1 + move: a new icon
                // grows its slot and scales in, so the neighbours glide instead of jumping. (A quitting app's
                // icon still leaves at once: the Repeater drops it.)
                property real appear: 0
                Component.onCompleted: appear = 1
                scale: appear
                Layout.preferredWidth: root.vertical ? -1 : implicitWidth * appear
                Layout.preferredHeight: root.vertical ? implicitHeight * appear : -1
                Behavior on appear { Anim { type: Anim.FastSpatial } }
                onMenuClosed: root.releaseFocus();
                onMenuOpened: (qsWindow) => {
                    root.setExtraWindowAndGrabFocus(qsWindow);
                }
            }
        }

        StyledText {
            id: separator
            Layout.alignment: Qt.AlignVCenter | Qt.AlignHCenter
            font.pixelSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colSubtext
            text: "•"
            visible: root.showSeparator && SystemTray.items.values.length > 0
        }
    }
}
