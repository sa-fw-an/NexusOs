import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.motion
import qs.modules.ii.bar as Bar
import "../bar/room/BarRoom.js" as BarRoom

Item { // Bar content region
    id: root

    property var screen: root.QsWindow.window?.screen
    property var brightnessMonitor: Brightness.getMonitorForScreen(screen)

    // who gives way when the bar is full (../bar/room/BarRoom.js, as in the bar across): the readings, the updates go and the
    // tray icons go behind their arrow, the date, the tray arrow; then fewer desktops around the one in use, and the battery last. Time and status icons stay.
    readonly property var endOrder: ["tray", "date", "trayArrow", "battery"]
    property var plan: null
    function gone(what: string): bool { return what === "readings" ? (root.plan?.start ?? 0) > 0 : (root.plan?.end ?? 0) > root.endOrder.indexOf(what); }
    readonly property real gap: Appearance.spacing.xs
    readonly property real groupGap: root.gap + (Config.options?.bar.borderless ? 1 + root.gap : 0)
    readonly property real lineBetween: 2 * Appearance.spacing.m + 1 // a line between two things of one group (BarGroup rowSpacing)
    readonly property real startEdge: topButton.visible ? topButton.Layout.topMargin + topButton.implicitHeight + root.gap : root.gap
    function topGroupNeed(level: int): real {
        return 2 * Appearance.spacing.s + mediaRing.implicitHeight + (level > 0 ? 0 : readings.implicitHeight + root.lineBetween) + root.groupGap;
    }
    function bottomGroupNeed(level: int): real {
        return 2 * Appearance.spacing.s + clock.timeHeight + (level > 1 ? 0 : clock.dateHeight) + (Battery.available && level <= 3 ? battery.implicitHeight + root.lineBetween : 0) + root.groupGap;
    }
    function endEdge(level: int): real {
        const known = [topFiller, sysTray, updatesButton, rightSidebarButton];
        const parts = [indicatorsColumnLayout.target, level > 2 ? 0 : level > 0 ? Math.min(sysTray.foldedWidth, sysTray.openWidth) : sysTray.openWidth, level > 0 || Updates.count === 0 ? 0 : updatesButton.implicitHeight].filter(h => h > 0);
        for (const c of bottomSectionColumnLayout.children) // whatever else is put into that column counts and stays
            if (!known.includes(c) && c.visible && c.implicitHeight > 0) parts.push(c.implicitHeight);
        return parts.reduce((a, b) => a + b + root.gap, Appearance.rounding.screenRounding);
    }
    readonly property var needs: ({
        length: root.height, slack: Appearance.room(12), centred: false, soft: root.endOrder.indexOf("battery"),
        start: [0, 1].map(l => root.startEdge + root.topGroupNeed(l)),
        end: [0, 1, 2, 3, 4].map(l => root.bottomGroupNeed(l) + root.endEdge(l)),
        cells: root.allCells, cell: workspacesWidget.workspaceButtonWidth,
        pad: 2 * middleCenterGroup.padding, least: 5
    })
    onNeedsChanged: {
        if (root.height <= 0) return;
        const p = BarRoom.plan(root.needs, root.plan);
        if (!BarRoom.same(p, root.plan)) root.plan = p;
    }
    readonly property int allCells: Math.round(workspacesWidget.implicitHeight / workspacesWidget.workspaceButtonWidth)
    readonly property int cells: Math.min(root.plan?.cells ?? 99, root.allCells)
    readonly property real middleAt: {
        const s = root.plan?.start ?? 0, e = root.plan?.end ?? 0;
        return BarRoom.place(root.height, root.topGroupNeed(s) + root.cells * workspacesWidget.workspaceButtonWidth + 2 * middleCenterGroup.padding + root.bottomGroupNeed(e), root.startEdge, root.endEdge(e));
    }

    component HorizontalBarSeparator: Rectangle {
        Layout.leftMargin: Appearance.sizes.baseBarHeight / 3
        Layout.rightMargin: Appearance.sizes.baseBarHeight / 3
        Layout.fillWidth: true
        implicitHeight: 1
        color: Appearance.colors.colOutlineVariant
    }

    // Background shadow
    Loader {
        active: Config.options.bar.showBackground && Config.options.bar.cornerStyle === 1
        anchors.fill: barBackground
        sourceComponent: StyledRectangularShadow {
            anchors.fill: undefined // The loader's anchors act on this, and this should not have any anchor
            target: barBackground
        }
    }
    // Background
    Rectangle {
        id: barBackground
        anchors {
            fill: parent
            margins: Config.options.bar.cornerStyle === 1 ? (Appearance.sizes.hyprlandGapsOut) : 0
        }
        color: Config.options.bar.showBackground ? Appearance.colors.colLayer0 : "transparent"
        radius: Config.options.bar.cornerStyle === 1 ? Appearance.rounding.windowRounding : 0
        border.width: Config.options.bar.cornerStyle === 1 ? 1 : 0
        border.color: Appearance.colors.colLayer0Border
    }

    FocusedScrollMouseArea { // Top section | scroll to change brightness
        id: barTopSectionMouseArea
        anchors.top: parent.top
        implicitHeight: topSectionColumnLayout.implicitHeight
        implicitWidth: Appearance.sizes.baseVerticalBarWidth
        height: middleSection.y
        width: Appearance.sizes.verticalBarWidth

        onScrollDown: Brightness.decreaseBrightness(root.brightnessMonitor) // this bar's screen
        onScrollUp: Brightness.increaseBrightness(root.brightnessMonitor)
        onMovedAway: GlobalStates.osdVolumeOpen = false // one switch for both
        Bar.SidebarPress { id: leftPress; left: true; screenName: root.screen?.name ?? "" }
        onPressed: leftPress.press()
        onClicked: leftPress.click()

        ColumnLayout { // Content
            id: topSectionColumnLayout
            anchors.fill: parent
            spacing: Appearance.spacing.s

            Bar.LeftSidebarButton { // Left sidebar button
                id: topButton
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: (Appearance.sizes.baseVerticalBarWidth - implicitWidth) / 2 + Appearance.sizes.hyprlandGapsOut
                colBackground: barTopSectionMouseArea.hovered ? Appearance.colors.colLayer1Hover : ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1)
            }

            Item {
                Layout.fillHeight: true
            }
            
        }
    }

    Column { // Middle section
        id: middleSection
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.middleAt
        spacing: Appearance.spacing.xs

        Bar.BarGroup {
            vertical: true
            padding: Appearance.spacing.s
            Resources {
                id: readings
                visible: !root.gone("readings")
                Layout.fillWidth: true
                Layout.fillHeight: false
            }
            
            HorizontalBarSeparator { visible: readings.visible }

            VerticalMedia {
                id: mediaRing
                Layout.fillWidth: true
                Layout.fillHeight: false
            }
        }

        HorizontalBarSeparator {
            visible: Config.options?.bar.borderless
        }

        Bar.BarGroup {
            id: middleCenterGroup
            vertical: true
            padding: Appearance.spacing.s

            Item { // a very low screen shows some of the desktops, the one in use always among them
                Layout.fillWidth: true
                implicitWidth: workspacesWidget.implicitWidth
                implicitHeight: root.cells * workspacesWidget.workspaceButtonWidth
                clip: root.cells < root.allCells
                Bar.Workspaces {
                    id: workspacesWidget
                    vertical: true
                    anchors { left: parent.left; right: parent.right }
                    height: implicitHeight
                    y: -workspaceButtonWidth * Math.max(0, Math.min(workspaceIndexInGroup - Math.floor(root.cells / 2), root.allCells - root.cells))
                    Behavior on y { Anim { type: Anim.FastSpatial } }
                    MouseArea {
                        // Right click: Mission Control
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton

                        onPressed: event => {
                            if (event.button === Qt.RightButton) {
                                Hyprland.dispatch(`hl.dsp.event("mc:toggle")`);
                            }
                        }
                    }
                }
            }
        }

        HorizontalBarSeparator {
            visible: Config.options?.bar.borderless
        }

        Bar.BarGroup {
            vertical: true
            padding: Appearance.spacing.s
            
            VerticalClockWidget {
                id: clock
                showDate: !root.gone("date")
                Layout.fillWidth: true
                Layout.fillHeight: false
            }

            HorizontalBarSeparator {
                visible: battery.visible
            }

            BatteryIndicator {
                id: battery
                visible: Battery.available && !root.gone("battery")
                Layout.fillWidth: true
                Layout.fillHeight: false
            }
            
        }
    }

    FocusedScrollMouseArea { // Bottom section | scroll to change volume
        id: barBottomSectionMouseArea

        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        implicitWidth: Appearance.sizes.baseVerticalBarWidth
        implicitHeight: bottomSectionColumnLayout.implicitHeight
        
        onScrollDown: Audio.decrementVolume();
        onScrollUp: Audio.incrementVolume();
        onMovedAway: GlobalStates.osdVolumeOpen = false;
        Bar.SidebarPress { id: rightPress; screenName: root.screen?.name ?? "" }
        onPressed: rightPress.press()
        onClicked: rightPress.click()

        ColumnLayout {
            id: bottomSectionColumnLayout
            anchors.fill: parent
            spacing: Appearance.spacing.xs

            Item { 
                id: topFiller
                Layout.fillWidth: true
                Layout.fillHeight: true 
            }

            Bar.SysTray {
                id: sysTray
                visible: !root.gone("trayArrow")
                folded: root.gone("tray") && foldedWidth < openWidth
                vertical: true
                Layout.fillWidth: true
                Layout.fillHeight: false
                invertSide: Config?.options.bar.bottom
            }

            SignButton { // updates waiting
                id: updatesButton
                visible: Updates.count > 0 && !root.gone("tray")
                tip: Updates.count === 1 ? Translation.tr("1 update available") : Translation.tr("%1 updates available").arg(Updates.count)
                symbol: "system_update_alt"
                figure: Updates.count
                onClicked: Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "open", "Updates"])
            }

            SignButton { // a recording: its length, and a click stops it
                visible: Recording.active
                tip: Translation.tr("Stop recording")
                symbol: "stop_circle"
                figure: Recording.time
                ink: Appearance.m3colors.m3error
                onClicked: Recording.stop()
            }

            RippleButton { // a program shares the screen; click: which one, and Stop (as in BarContent.qml)
                id: shareButton
                visible: ScreenShare.shown
                Layout.alignment: Qt.AlignHCenter
                Layout.fillHeight: false
                implicitWidth: shareIcon.implicitWidth + 5 * 2
                implicitHeight: shareIcon.implicitHeight + 6 * 2
                buttonRadius: Appearance.rounding.small
                colBackground: ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1)
                colBackgroundHover: Appearance.colors.colLayer1Hover
                colRipple: Appearance.colors.colLayer1Active
                onClicked: ScreenShare.ask()
                Accessible.name: ScreenShare.line
                PopupToolTip {
                    extraVisibleCondition: shareButton.hovered
                    anchorEdges: Config.options.bar.bottom ? Edges.Left : Edges.Right
                    text: ScreenShare.line
                }
                MaterialSymbol {
                    id: shareIcon
                    anchors.centerIn: parent
                    text: "screen_share"
                    iconSize: Appearance.font.pixelSize.larger
                    color: Appearance.m3colors.m3error
                }
            }

            RippleButton { // Right sidebar button
                id: rightSidebarButton

                Layout.alignment: Qt.AlignBottom | Qt.AlignHCenter
                Layout.bottomMargin: Appearance.rounding.screenRounding
                Layout.fillHeight: false

                implicitHeight: indicatorsColumnLayout.implicitHeight + 4 * 2
                implicitWidth: indicatorsColumnLayout.implicitWidth + 6 * 2

                buttonRadius: Appearance.rounding.full
                colBackground: barBottomSectionMouseArea.hovered ? Appearance.colors.colLayer1Hover : ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1)
                colBackgroundHover: Appearance.colors.colLayer1Hover
                colRipple: Appearance.colors.colLayer1Active
                colBackgroundToggled: Appearance.colors.colSecondaryContainer
                colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
                colRippleToggled: Appearance.colors.colSecondaryContainerActive
                toggled: GlobalStates.sidebarRightOpen || rightPress.open // opens the Dashboard while the sidebar is off
                property color colText: toggled ? Appearance.m3colors.m3onSecondaryContainer : Appearance.colors.colOnLayer0

                Behavior on colText {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }

                downAction: () => rightPress.press()
                onClicked: rightPress.click()
                Accessible.name: Translation.tr("Quick settings")
                Accessible.description: statusTip.text
                Accessible.onPressAction: rightPress.click()

                Bar.StatusTip {
                    id: statusTip
                    extraVisibleCondition: rightSidebarButton.hovered && !rightPress.open
                    anchorEdges: Config.options.bar.bottom ? Edges.Left : Edges.Right
                }

                ColumnLayout {
                    id: indicatorsColumnLayout
                    anchors.centerIn: parent
                    property real realSpacing: 6
                    // how high the button will be when everything that is moving has arrived, and what is still on its way out
                    readonly property real target: {
                        const icon = networkIcon.implicitHeight;
                        const h = [soundIcon.reveal ? icon : 0, micIcon.reveal ? icon : 0, xkbIndicator.active ? xkbIndicator.implicitHeight : 0,
                            bellIcon.reveal ? notificationUnreadCount.implicitHeight : 0, remoteDown.shown ? remoteDown.implicitHeight : 0, icon, BluetoothStatus.available ? icon : 0].filter(x => x > 0);
                        return h.reduce((a, b) => a + b, 0) + (h.length - 1) * realSpacing + 4 * 2
                            + [soundIcon, micIcon, bellIcon].reduce((a, i) => a + (!i.reveal && i.implicitHeight > 0 ? i.implicitHeight + realSpacing : 0), 0);
                    }
                    spacing: 0

                    Revealer {
                        vertical: true
                        id: soundIcon
                        reveal: Audio.sink?.audio?.muted ?? false
                        Layout.fillWidth: true
                        Layout.bottomMargin: reveal ? indicatorsColumnLayout.realSpacing : 0
                        Behavior on Layout.bottomMargin {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }
                        MaterialSymbol {
                            text: "volume_off"
                            iconSize: Appearance.font.pixelSize.larger
                            color: rightSidebarButton.colText
                        }
                    }
                    Revealer {
                        vertical: true
                        id: micIcon
                        reveal: Audio.mic?.muted ?? false
                        Layout.fillWidth: true
                        Layout.bottomMargin: reveal ? indicatorsColumnLayout.realSpacing : 0
                        Behavior on Layout.bottomMargin {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }
                        MaterialSymbol {
                            text: "mic_off"
                            iconSize: Appearance.font.pixelSize.larger
                            color: rightSidebarButton.colText
                        }
                    }
                    Bar.HyprlandXkbIndicator {
                        id: xkbIndicator
                        vertical: true
                        Layout.alignment: Qt.AlignHCenter
                        Layout.bottomMargin: indicatorsColumnLayout.realSpacing
                        color: rightSidebarButton.colText
                    }
                    Revealer {
                        vertical: true
                        id: bellIcon
                        reveal: Notifications.silent || Notifications.unread > 0
                        Layout.fillWidth: true
                        Layout.bottomMargin: reveal ? indicatorsColumnLayout.realSpacing : 0
                        implicitHeight: reveal ? notificationUnreadCount.implicitHeight : 0
                        implicitWidth: reveal ? notificationUnreadCount.implicitWidth : 0
                        Behavior on Layout.bottomMargin {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }
                        Bar.NotificationUnreadCount {
                            id: notificationUnreadCount
                        }
                    }
                    Bar.RemoteDown {
                        id: remoteDown
                        Layout.alignment: Qt.AlignHCenter
                        Layout.bottomMargin: indicatorsColumnLayout.realSpacing
                        visible: shown
                        tipEdges: Config.options.bar.bottom ? Edges.Left : Edges.Right
                    }
                    MaterialSymbol {
                        id: networkIcon
                        text: Network.materialSymbol
                        iconSize: Appearance.font.pixelSize.larger
                        color: rightSidebarButton.colText
                    }
                    MaterialSymbol {
                        Layout.topMargin: indicatorsColumnLayout.realSpacing
                        visible: BluetoothStatus.available
                        text: BluetoothStatus.connected ? "bluetooth_connected" : BluetoothStatus.enabled ? "bluetooth" : "bluetooth_disabled"
                        iconSize: Appearance.font.pixelSize.larger
                        color: rightSidebarButton.colText
                    }
                }
            }
        }
    }
}
