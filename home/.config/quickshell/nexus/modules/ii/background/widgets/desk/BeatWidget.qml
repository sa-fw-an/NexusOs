import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs
import qs.services
import qs.services.media
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.desk.cookie

// Beat: now playing.
//  S / M: album art cut into a cookie that turns slowly while music plays, ringed by a visualiser.
//  L:     a wide visualiser panel (primary -> tertiary bars with smooth falloff) under the track row.
// Levels come from the shared AudioLevels service (one cava for the whole shell, runs only while
// audio flows). The wide panel asks for full rate (fullRateUsers) only while it is visible and live.
DeskWidget {
    id: root
    layoutSizes: ["l"]

    readonly property bool wide: sizeName === "l"
    readonly property var player: MprisController.activePlayer
    readonly property bool playing: MprisController.isPlaying
    readonly property string art: player?.trackArtUrl ?? ""
    readonly property bool audioLive: AudioLevels.active && root.live
    readonly property var levels: AudioLevels.active ? AudioLevels.bars : []
    function levelAt(i, n) { // resample the 24 bands to n bars
        const src = levels, m = src.length;
        if (m === 0) return 0.08 + 0.06 * Math.abs(Math.sin(i * 0.9));
        const t = i * (m - 1) / Math.max(1, n - 1), a = Math.floor(t), f = t - a;
        return (src[a] ?? 0) * (1 - f) + (src[Math.min(m - 1, a + 1)] ?? 0) * f;
    }

    // full-rate frames only for the big panel, only while someone can see it
    property bool fullRate: false
    function syncRate() {
        const want = wide && audioLive;
        if (want === fullRate) return;
        AudioLevels.fullRateUsers += want ? 1 : -1;
        fullRate = want;
    }
    onWideChanged: syncRate()
    onAudioLiveChanged: syncRate()
    Component.onDestruction: if (fullRate) AudioLevels.fullRateUsers -= 1

    // Cookie skin: shapes floating on the wallpaper like the clock. Ink skin / alternate sizes: a card.
    readonly property bool useCookie: root.skin !== "ink" && !root.wide
    Loader {
        id: layoutLoader
        sourceComponent: root.useCookie ? cookieLayout : cardLayout
        onLoaded: { root.card = item; item.skin = root.skin; if (root.live) item.enter(); }
    }
    Component {
        id: cardLayout
        HomeCard {
            id: card
            title: Translation.tr("Beat")
            showHeader: false
            contentWidth: root.wide ? 560 : 276

            RowLayout {
                Layout.fillWidth: true
                spacing: 14
                function enterAt(i) { spin.restart(); }
                NumberAnimation { id: spin; target: disc; property: "rotation"; from: -40; to: 0; duration: Kit.slow * 2; easing.type: Easing.OutCubic }

                Item {
                    readonly property real box: root.wide ? 64 : 112
                    implicitWidth: box
                    implicitHeight: box
                    // visualiser ring (cookie skin, S/M)
                    Repeater {
                        model: (card.ink || root.wide) ? 0 : 24
                        delegate: Item {
                            required property int index
                            width: 112; height: 112
                            rotation: index * 15
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 1
                                width: 3
                                height: 4 + 9 * root.levelAt(index, 24)
                                radius: 1.5
                                color: Kit.mix(Kit.c.colTertiary, Kit.c.colPrimary, index / 23)
                                opacity: AudioLevels.active ? 0.95 : 0.4
                                Behavior on height { NumberAnimation { duration: Appearance.animation.motion.scaled(120); easing.type: Easing.OutCubic } }
                            }
                        }
                    }
                    Item {
                        id: disc
                        anchors.centerIn: parent
                        width: card.ink ? parent.box - 12 : (root.wide ? parent.box : 84)
                        height: width
                        MaterialShape { id: discMask; anchors.fill: parent; implicitSize: parent.width; shape: MaterialShape.Shape.Cookie12Sided; color: "white"; visible: false }
                        Item {
                            anchors.fill: parent
                            layer.enabled: !card.ink
                            layer.effect: OpacityMask { maskSource: discMask }
                            Rectangle { anchors.fill: parent; color: Kit.container("primary") }
                            KitIcon { anchors.centerIn: parent; visible: artImg.status !== Image.Ready; text: "music_note"; iconSize: parent.width * 0.4; color: Kit.onContainer("primary") }
                            Image {
                                id: artImg
                                anchors.fill: parent
                                source: root.art
                                fillMode: Image.PreserveAspectCrop
                                sourceSize: Qt.size(168, 168)
                                asynchronous: true
                                cache: true
                            }
                        }
                        Rectangle { visible: card.ink; anchors.fill: parent; color: "transparent"; border.width: 1; border.color: Kit.ink }
                        RotationAnimation on rotation {
                            running: root.playing && root.live && !card.ink && !Appearance.reduceMotion
                            from: 0; to: 360; duration: 24000; loops: Animation.Infinite
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    MorphText {
                        Layout.fillWidth: true
                        text: root.player?.trackTitle || (AudioLevels.streamApp ? AudioLevels.streamApp : "Nothing playing")
                        font.family: card.ink ? Kit.fontMono : Kit.fontUi
                        font.pixelSize: Appearance.font.pixelSize.normal
                        font.weight: Font.DemiBold
                        color: card.ink ? Kit.ink : Kit.text
                        elide: Text.ElideRight
                    }
                    KitText {
                        Layout.fillWidth: true
                        text: root.player?.trackArtist || (root.player ? (root.player.identity ?? "") : "Play something")
                        font.family: card.ink ? Kit.fontMono : Kit.fontUi
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: card.ink ? Kit.ink : Kit.subtext
                        elide: Text.ElideRight
                    }
                    Row {
                        visible: !root.wide
                        Layout.topMargin: 8
                        spacing: 6
                        opacity: root.player ? 1 : 0.4
                        BeatButton { ink: card.ink; glyph: "skip_previous"; onActivated: MprisController.previous() }
                        BeatButton { ink: card.ink; glyph: root.playing ? "pause" : "play_arrow"; primary: true; onActivated: MprisController.togglePlaying() }
                        BeatButton { ink: card.ink; glyph: "skip_next"; onActivated: MprisController.next() }
                    }
                    Row { // ink S/M: chunky bars
                        visible: card.ink && !root.wide
                        Layout.topMargin: 8
                        spacing: 2
                        Repeater {
                            model: (card.ink && !root.wide) ? 14 : 0
                            delegate: Item {
                                required property int index
                                width: 7; height: 24
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    width: 7
                                    height: 3 + 21 * root.levelAt(index, 14)
                                    color: Kit.ink
                                    Behavior on height { NumberAnimation { duration: Appearance.animation.motion.scaled(120); easing.type: Easing.OutCubic } }
                                }
                            }
                        }
                    }
                }
                Row { // wide: controls on the right of the track row
                    visible: root.wide
                    spacing: 6
                    opacity: root.player ? 1 : 0.4
                    BeatButton { ink: card.ink; glyph: "skip_previous"; onActivated: MprisController.previous() }
                    BeatButton { ink: card.ink; glyph: root.playing ? "pause" : "play_arrow"; primary: true; onActivated: MprisController.togglePlaying() }
                    BeatButton { ink: card.ink; glyph: "skip_next"; onActivated: MprisController.next() }
                }
            }

            // L: wide visualiser panel
            Rectangle {
                visible: root.wide
                Layout.fillWidth: true
                Layout.topMargin: 12
                implicitHeight: 150
                radius: card.ink ? 0 : 12
                color: card.ink ? "transparent" : Kit.well
                border.width: card.ink ? 1 : 0
                border.color: Kit.ink
                Row {
                    id: bars
                    anchors { fill: parent; margins: 12 }
                    readonly property int n: 48
                    spacing: 3
                    Repeater {
                        model: root.wide ? bars.n : 0
                        delegate: Item {
                            id: barCell
                            required property int index
                            width: (bars.width - (bars.n - 1) * bars.spacing) / bars.n
                            height: bars.height
                            // fast rise, slower fall (falloff)
                            property real lv: root.levelAt(index, bars.n)
                            property real shown: 0
                            onLvChanged: { if (lv >= shown) { fall.stop(); shown = lv; } else { fall.to = lv; fall.restart(); } }
                            NumberAnimation { id: fall; target: barCell; property: "shown"; duration: Appearance.animation.motion.scaled(260); easing.type: Easing.OutCubic }
                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: Math.max(card.ink ? 2 : width, barCell.height * Math.min(1, barCell.shown))
                                radius: card.ink ? 0 : width / 2
                                color: card.ink ? Kit.ink : Kit.mix(Kit.c.colTertiary, Kit.c.colPrimary, index / (bars.n - 1))
                                opacity: AudioLevels.active ? 1 : 0.35
                                Behavior on opacity { NumberAnimation { duration: Kit.med } }
                            }
                        }
                    }
                }
                KitText {
                    anchors.centerIn: parent
                    visible: !AudioLevels.active
                    text: Translation.tr("Silence")
                    font.family: card.ink ? Kit.fontMono : Kit.fontUi
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: card.ink ? Kit.ink : Kit.subtext
                }
            }
        }
    }
    Component {
        id: cookieLayout
        BeatCookie {
            live: root.live
        }
    }

}
