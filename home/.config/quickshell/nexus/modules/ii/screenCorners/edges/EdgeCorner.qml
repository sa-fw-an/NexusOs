import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import qs.services.dashboard
import QtQuick
import QtQuick.Controls

RoundCorner {
    id: cornerWidget
    required property var win
    readonly property Item openArea: sidebarCornerOpenInteractionLoader.active ? sidebarCornerOpenInteractionLoader : null
    anchors.top: cornerWidget.isTop ? parent.top : undefined
    anchors.bottom: cornerWidget.isBottom ? parent.bottom : undefined
    width: implicitWidth
    height: implicitHeight
    rightVisualMargin: (win.deadPixel && cornerWidget.isRight) * 1
    bottomVisualMargin: (win.deadPixel && cornerWidget.isBottom) * 1

    implicitSize: Appearance.rounding.screenRounding
    color: Qt.rgba(0, 0, 0, win.square || !win.round ? 0 : 1)
    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
    implicitHeight: Math.max(implicitSize, sidebarCornerOpenInteractionLoader.implicitHeight)
    implicitWidth: Math.max(implicitSize, sidebarCornerOpenInteractionLoader.implicitWidth)

    Loader {
        id: sidebarCornerOpenInteractionLoader
        active: {
            if (!Config.options.sidebar.cornerOpen.enable) return false;
            if (cornerWidget.win.fullscreen) return false;
            if (cornerWidget.isLeft && !Dashboard.leftSidebarOn) return false; // the Dashboard is on the right
            return (Config.options.sidebar.cornerOpen.bottom == cornerWidget.isBottom);
        }
        anchors {
            top: (cornerWidget.isTopLeft || cornerWidget.isTopRight) ? parent.top : undefined
            bottom: (cornerWidget.isBottomLeft || cornerWidget.isBottomRight) ? parent.bottom : undefined
            left: (cornerWidget.isLeft) ? parent.left : undefined
            right: (cornerWidget.isTopRight || cornerWidget.isBottomRight) ? parent.right : undefined
        }

        sourceComponent: FocusedScrollMouseArea {
            id: mouseArea
            implicitWidth: Config.options.sidebar.cornerOpen.cornerRegionWidth
            implicitHeight: Config.options.sidebar.cornerOpen.cornerRegionHeight
            hoverEnabled: true
            property bool fired: false // once per entry (Noctalia hot_corners.cpp: disarmed until the pointer leaves)
            onExited: fired = false
            onPositionChanged: {
                if (fired) return;
                if (!Config.options.sidebar.cornerOpen.clicklessCornerEnd) return;
                const verticalOffset = Config.options.sidebar.cornerOpen.clicklessCornerVerticalOffset;
                const correctX = (cornerWidget.isRight && mouseArea.mouseX >= mouseArea.width - 2) || (cornerWidget.isLeft && mouseArea.mouseX <= 2);
                const correctY = (cornerWidget.isTop && mouseArea.mouseY > verticalOffset || cornerWidget.isBottom && mouseArea.mouseY < mouseArea.height - verticalOffset);
                if (correctX && correctY) {
                    fired = true;
                    cornerWidget.win.actionForCorner[cornerWidget.corner](cornerWidget.win.screen);
                }
            }
            onEntered: {
                if (Config.options.sidebar.cornerOpen.clickless && !fired) {
                    fired = true;
                    cornerWidget.win.actionForCorner[cornerWidget.corner](cornerWidget.win.screen);
                }
            }
            onPressed: {
                fired = true;
                cornerWidget.win.actionForCorner[cornerWidget.corner](cornerWidget.win.screen);
            }
            onScrollDown: {
                if (!Config.options.sidebar.cornerOpen.valueScroll)
                    return;
                if (cornerWidget.isLeft)
                    Brightness.decreaseBrightness(cornerWidget.win.brightnessMonitor)
                else Audio.decrementVolume(); // null-safe, never below 0
            }
            onScrollUp: {
                if (!Config.options.sidebar.cornerOpen.valueScroll)
                    return;
                if (cornerWidget.isLeft)
                    Brightness.increaseBrightness(cornerWidget.win.brightnessMonitor)
                else Audio.incrementVolume(); // keeps an over-amplified level
            }
            onMovedAway: {
                if (!Config.options.sidebar.cornerOpen.valueScroll)
                    return;
                if (cornerWidget.isLeft)
                    GlobalStates.osdBrightnessOpen = false;
                else
                    GlobalStates.osdVolumeOpen = false;
            }

            Loader {
                active: Config.options.sidebar.cornerOpen.visualize
                anchors.fill: parent
                sourceComponent: Rectangle {
                    color: Appearance.colors.colPrimary
                }
            }
        }
    }
}
