import qs.modules.common
import qs.modules.common.widgets
import qs.services
import qs.services.media
import qs.services.island
import qs
import qs.modules.common.functions

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Services.Mpris

// NexusOS media island pill: "♪ Title – Artist" while something is playing or paused, or any app
// is playing audio (title = that app's name); hidden otherwise. While audio flows the note turns
// into a tiny live visualizer fed by the shared AudioLevels service and the pill breathes with it. Left click grows it into the media card (MediaIslandCard.qml), middle = play/pause,
// right / forward = next, back = previous.
Item {
    id: root
    readonly property MprisPlayer activePlayer: MprisController.activePlayer
    readonly property string cleanedTitle: MediaIsland.title
    readonly property string artist: MediaIsland.artist
    readonly property string screenName: root.QsWindow.window?.screen?.name ?? ""
    // live visualizer only on the bar of the screen the user is on (other bars show the note), and
    // not while the card is open (its halo is the visualizer then; saves a bar redraw per frame)
    readonly property bool liveHere: AudioLevels.active && !Appearance.reduceMotion && root.screenName === ActiveScreen.name && !MediaIsland.open
    readonly property bool toastHere: DynamicIsland.mapped && root.screenName === ActiveScreen.name && !MediaIsland.mapped
    readonly property bool cardHere: MediaIsland.mapped && MediaIsland.screenName === root.screenName
    readonly property real maxPillWidth: 320
    // named for AT-SPI / Orca (the bar exposed only unnamed frames; GNOME Shell panel buttons name themselves)
    Accessible.role: Accessible.Button
    Accessible.name: root.artist ? `${root.cleanedTitle} – ${root.artist}` : root.cleanedTitle
    Accessible.description: Translation.tr("Media controls")
    Accessible.onPressAction: MediaIsland.timerPill ? (GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen) : MediaIsland.toggle(root.screenName)

    visible: MediaIsland.showPill
    Layout.fillHeight: true
    Layout.maximumWidth: root.maxPillWidth
    implicitWidth: Math.min(root.maxPillWidth, pillRow.implicitWidth + 20)
    implicitHeight: Appearance.sizes.barHeight

    // pill rectangle in screen coordinates (the bar window spans its screen from x = 0, y = 0); while
    // the pill is hidden, events grow out of the middle of its bar group instead
    function pillRect() {
        if (root.visible && root.width > 0) {
            const p = pill.mapToItem(null, 0, 0);
            return Qt.rect(p.x, p.y, pill.width, pill.height);
        }
        // no pill to grow out of -> grow out of the bar's centre, where the capsule / card settle (the middle of this
        // left bar group is ~300 px off).
        const g = root.parent ?? root;
        const c = g.mapToItem(null, g.width / 2, g.height / 2);
        const sw = root.QsWindow.window?.width ?? 0;
        return Qt.rect((sw > 0 ? sw / 2 : c.x) - 20, c.y - 14, 40, 28);
    }

    Rectangle {
        id: pill
        anchors {
            left: parent.left
            right: parent.right
            verticalCenter: parent.verticalCenter
        }
        height: 28
        radius: Appearance.rounding.verysmall // flat box, not a pill
        color: root.cardHere && MediaIsland.open ? Appearance.colors.colSecondaryContainer
            : mouseArea.containsMouse ? Appearance.colors.colLayer1Hover
            : ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1)
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        Rectangle { // breathes with the music (primary tint follows the overall level)
            anchors.fill: parent
            radius: parent.radius
            color: Appearance.colors.colPrimary
            opacity: root.liveHere ? Math.min(0.16, AudioLevels.level * 0.35) : 0
        }

        RowLayout {
            id: pillRow
            anchors {
                fill: parent
                leftMargin: Appearance.spacing.s
                rightMargin: Appearance.spacing.s
            }
            spacing: Appearance.spacing.s

            Item { // note icon, or a tiny live visualizer while audio flows
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 16
                implicitHeight: 16
                Shape { // pomodoro running (no media): countdown ring
                    visible: MediaIsland.timerPill
                    anchors.centerIn: parent
                    width: 16
                    height: 16
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: Appearance.colors.colPrimary
                        strokeWidth: 2.5
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        PathAngleArc {
                            centerX: 8; centerY: 8; radiusX: 6.5; radiusY: 6.5
                            startAngle: -90
                            sweepAngle: -360 * MediaIsland.timerFraction
                        }
                    }
                }
                MaterialSymbol {
                    visible: !MediaIsland.timerPill
                    anchors.centerIn: parent
                    text: "music_note"
                    fill: 0
                    iconSize: Appearance.font.pixelSize.normal
                    opacity: root.liveHere ? 0 : 1
                    color: root.activePlayer?.isPlaying ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                    Behavior on opacity {
                        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                    }
                }
                Row {
                    anchors.centerIn: parent
                    spacing: Appearance.spacing.xxs
                    opacity: root.liveHere ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity {
                        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                    }
                    Repeater {
                        model: 4
                        Rectangle {
                            required property int index
                            // bass, low-mid, mid, presence: averaged groups of the 24 cava bars
                            readonly property real v: {
                                // no dependency on the 15 fps frames while hidden (other screens, card open)
                                const b = root.liveHere ? AudioLevels.bars : [];
                                if (b.length === 0) return 0;
                                const from = [0, 3, 8, 14][index], to = [3, 8, 14, 24][index];
                                let s = 0;
                                for (let i = from; i < to && i < b.length; i++) s += b[i];
                                return Math.min(1, s / (to - from) * 1.4);
                            }
                            anchors.verticalCenter: parent.verticalCenter
                            width: 2.5
                            radius: 1.25
                            height: 3 + v * 13
                            color: Appearance.colors.colPrimary
                        }
                    }
                }
            }
            StyledText {
                id: pillLabel
                Layout.alignment: Qt.AlignVCenter
                Layout.fillWidth: true
                elide: Text.ElideRight
                color: root.cardHere && MediaIsland.open ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                text: root.artist ? `${root.cleanedTitle} – ${root.artist}` : root.cleanedTitle
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.MiddleButton | Qt.BackButton | Qt.ForwardButton | Qt.RightButton | Qt.LeftButton
        PanelPress {
            id: cardPress
            open: MediaIsland.open && root.screenName === MediaIsland.screenName
            onShow: MediaIsland.show(root.screenName)
            onHide: MediaIsland.hide()
        }
        SidebarPress { id: timerPress; screenName: root.screenName }
        onPressed: { cardPress.press(); timerPress.press(); }
        onClicked: event => {
            if (event.button === Qt.MiddleButton) {
                root.activePlayer?.togglePlaying();
            } else if (event.button === Qt.BackButton) {
                root.activePlayer?.previous();
            } else if (event.button === Qt.ForwardButton || event.button === Qt.RightButton) {
                root.activePlayer?.next();
            } else if (event.button === Qt.LeftButton) {
                if (MediaIsland.timerPill) timerPress.click();
                else cardPress.click();
            }
        }
    }

    // the pill stops at 320 px; a cut title shows in full (macOS menu bar extras)
    PopupToolTip {
        extraVisibleCondition: mouseArea.containsMouse && pillLabel.truncated && !MediaIsland.open
        anchorEdges: Config.options.bar.bottom ? Edges.Top : Edges.Bottom
        text: pillLabel.text
    }

    // The card lives with the pill of the screen it opens on, so it can grow out of it.
    LazyLoader {
        active: root.cardHere
        component: MediaIslandCard {
            screen: root.QsWindow.window?.screen ?? null
            pillRect: root.pillRect()
            low: Config.options.bar.bottom && !Config.options.bar.vertical
        }
    }

    // Dynamic Island events (volume, charging, downloads, logins, ...) morph out of the same pill
    LazyLoader {
        active: root.toastHere
        component: IslandToast {
            screen: root.QsWindow.window?.screen ?? null
            pillRect: root.pillRect()
            low: Config.options.bar.bottom && !Config.options.bar.vertical
        }
    }
}
