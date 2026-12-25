import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import qs.services.pulse
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.place

AbstractBackgroundWidget {
    id: root

    // Moved like the cards (place/Grab.qml), but not on their grid: it stays where it is dropped and sticks to
    // the margins, the middle of the screen and card edges. It follows the pointer 1:1; an outline shows the
    // place when it will land somewhere else (an edge, or the nearest free place). Right click or Esc puts it back.
    draggable: false
    scale: 1
    cursorShape: held ? Qt.ClosedHandCursor : placementStrategy === "free" ? Qt.OpenHandCursor : Qt.ArrowCursor
    property bool held: false
    property var land: null
    readonly property bool elsewhere: land !== null && Math.abs(land.x - grab.itemX) + Math.abs(land.y - grab.itemY) > 2
    property bool carried: false // the same, but changed first: the place and its animation both hung on `held`, and the
                                 // place was quicker, so a widget let go jumped home in one frame instead of gliding
    animateXPos: !carried
    animateYPos: !carried
    function letGo() { carried = false; held = false; land = null; }
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    onClicked: mouse => { // its own menu, like the other widgets
        if (mouse.button !== Qt.RightButton || grab.swallow || GlobalStates.screenLocked) return;
        const at = root.mapToItem(null, mouse.x, mouse.y);
        WidgetRegistry.requestMenu("clock", root.QsWindow.window?.screen?.name ?? "", at.x, at.y);
    }
    function stopMove() { grab.cancel(); }
    onHeldChanged: WidgetRegistry.clockHeld = held ? root : null
    Component.onDestruction: if (WidgetRegistry.clockHeld === root) WidgetRegistry.clockHeld = null
    function publishSize() { if (!GlobalStates.screenLocked && width > 40 && height > 40) WidgetRegistry.clockSize = Qt.size(width, height); }
    onWidthChanged: publishSize()
    onHeightChanged: publishSize()
    Grab {
        id: grab
        area: root
        space: root.parent
        armed: root.placementStrategy === "free" && !GlobalStates.screenLocked
        onStarted: { root.carried = true; root.held = true; }
        onMoved: root.land = WidgetRegistry.clockPlace(itemX, itemY, root.width, root.height, root.scaledScreenWidth, root.scaledScreenHeight)
        onDropped: { if (root.land) WidgetRegistry.moveClock(root.land.x, root.land.y); root.letGo(); }
        onCancelled: root.letGo()
    }
    Rectangle {
        visible: root.held && root.land !== null && root.elsewhere
        parent: root.parent
        x: root.land?.x ?? 0; y: root.land?.y ?? 0
        width: root.width; height: root.height
        radius: Appearance.rounding.windowRounding
        color: Qt.alpha(Appearance.colors.colPrimary, 0.22)
        border.width: 2
        border.color: Appearance.colors.colPrimary
    }

    configEntryName: "clock"

    implicitHeight: contentColumn.implicitHeight
    implicitWidth: contentColumn.implicitWidth

    readonly property string clockStyle: GlobalStates.screenLocked ? Config.options.background.widgets.clock.styleLocked : Config.options.background.widgets.clock.style
    readonly property bool forceCenter: (GlobalStates.screenLocked && Config.options.lock.centerClock)
    readonly property bool shouldShow: (!Config.options.background.widgets.clock.showOnlyWhenLocked || GlobalStates.screenLocked)
    property bool wallpaperSafetyTriggered: false
    needsColText: clockStyle === "digital"
    x: forceCenter ? ((root.screenWidth - root.width) / 2) : held ? grab.itemX : targetX
    y: forceCenter ? ((root.screenHeight - root.height) / 2) : held ? grab.itemY : targetY
    visibleWhenLocked: true

    property var textHorizontalAlignment: {
        if (!Config.options.background.widgets.clock.digital.adaptiveAlignment || root.forceCenter || Config.options.background.widgets.clock.digital.vertical) 
            return Text.AlignHCenter;
        if (root.x < root.scaledScreenWidth / 3)
            return Text.AlignLeft;
        if (root.x > root.scaledScreenWidth * 2 / 3)
            return Text.AlignRight;
        return Text.AlignHCenter;
    }

    Column {
        id: contentColumn
        anchors.centerIn: parent
        spacing: 10

        FadeLoader {
            id: cookieClockLoader
            anchors.horizontalCenter: parent.horizontalCenter
            shown: root.clockStyle === "cookie" && (root.shouldShow)
            fade: false
            sourceComponent: Column {
                spacing: 10
                CookieClock {
                    id: cookieFace
                    anchors.horizontalCenter: parent.horizontalCenter
                    // NexusOS Cookie Pulse while locked: breathe with the bass (transform only)
                    // not while every screen is DPMS-off (lid closed: nobody sees it; cava stops)
                    readonly property bool pulsing: GlobalStates.screenLocked && HyprlandData.screensOn && (Config.options.background.widgets.cookiePulse ?? true)
                    onPulsingChanged: pulsing ? CookiePulse.acquire() : CookiePulse.release()
                    Component.onDestruction: if (pulsing) CookiePulse.release()
                    transform: Scale {
                        origin.x: cookieFace.width / 2; origin.y: cookieFace.height / 2
                        xScale: cookieFace.pulsing ? 1 + CookiePulse.bass * 0.015 : 1
                        yScale: xScale
                        Behavior on xScale { NumberAnimation { duration: 66 } }
                    }
                }
                FadeLoader {
                    anchors.horizontalCenter: parent.horizontalCenter
                    shown: Config.options.background.widgets.clock.quote.enable && Config.options.background.widgets.clock.quote.text !== ""
                    sourceComponent: CookieQuote {}
                }
            }
        }

        FadeLoader {
            id: digitalClockLoader
            anchors.horizontalCenter: parent.horizontalCenter
            shown: root.clockStyle === "digital" && (root.shouldShow)
            fade: false
            sourceComponent: DigitalClock {
                colText: root.colText
                textHorizontalAlignment: root.textHorizontalAlignment
            }
        }
        StatusRow {
            anchors.horizontalCenter: parent.horizontalCenter
        }
    }

    component StatusRow: Item {
        id: statusText
        implicitHeight: statusTextBg.implicitHeight
        implicitWidth: statusTextBg.implicitWidth
        StyledRectangularShadow {
            target: statusTextBg
            visible: statusTextBg.visible && root.clockStyle === "cookie"
            opacity: statusTextBg.opacity
        }
        Rectangle {
            id: statusTextBg
            anchors.centerIn: parent
            clip: true
            opacity: (safetyStatusText.shown || lockStatusText.shown) ? 1 : 0
            visible: opacity > 0
            implicitHeight: statusTextRow.implicitHeight + 5 * 2
            implicitWidth: statusTextRow.implicitWidth + 5 * 2
            radius: Appearance.rounding.small
            color: ColorUtils.transparentize(Appearance.colors.colSecondaryContainer, root.clockStyle === "cookie" ? 0 : 1)

            Behavior on implicitWidth {
                animation: Appearance.animation.elementResize.numberAnimation.createObject(this)
            }
            Behavior on implicitHeight {
                animation: Appearance.animation.elementResize.numberAnimation.createObject(this)
            }
            Behavior on opacity {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }

            RowLayout {
                id: statusTextRow
                anchors.centerIn: parent
                spacing: 14
                Item {
                    Layout.fillWidth: root.textHorizontalAlignment !== Text.AlignLeft
                    implicitWidth: 1
                }
                ClockStatusText {
                    id: safetyStatusText
                    shown: root.wallpaperSafetyTriggered
                    statusIcon: "hide_image"
                    statusText: Translation.tr("Wallpaper safety enforced")
                }
                ClockStatusText {
                    id: lockStatusText
                    shown: GlobalStates.screenLocked && Config.options.lock.showLockedText
                    statusIcon: "lock"
                    statusText: Translation.tr("Locked")
                }
                Item {
                    Layout.fillWidth: root.textHorizontalAlignment !== Text.AlignRight
                    implicitWidth: 1
                }
            }
        }
    }

    component ClockStatusText: Row {
        id: statusTextRow
        property alias statusIcon: statusIconWidget.text
        property alias statusText: statusTextWidget.text
        property bool shown: true
        property color textColor: root.clockStyle === "cookie" ? Appearance.colors.colOnSecondaryContainer : root.colText
        opacity: shown ? 1 : 0
        visible: opacity > 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        spacing: 4
        MaterialSymbol {
            id: statusIconWidget
            anchors.verticalCenter: statusTextRow.verticalCenter
            iconSize: Appearance.font.pixelSize.huge
            color: statusTextRow.textColor
            style: Text.Raised
            styleColor: Appearance.colors.colShadow
        }
        ClockText {
            id: statusTextWidget
            color: statusTextRow.textColor
            horizontalAlignment: root.textHorizontalAlignment
            anchors.verticalCenter: statusTextRow.verticalCenter
            font {
                pixelSize: Appearance.font.pixelSize.large
                weight: Font.Normal
            }
            style: Text.Raised
            styleColor: Appearance.colors.colShadow
        }
    }
}
