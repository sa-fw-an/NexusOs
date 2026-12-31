import QtQuick
import qs.modules.common.effects
import qs.services
import qs.services.media
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.ii.background.widgets.kit

// Beat in the clock's language: a 12-sided sine-cookie whose edge pulses with the music
// (AudioLevels, shared cava), the album art spinning in its middle like a record, and the controls
// as bubbles hugging the cookie's rim the way the clock's date bubbles do. Track in a pill below.
Item {
    id: b
    property string skin: "cookie"
    property bool live: true
    readonly property var player: MprisController.activePlayer
    readonly property bool playing: MprisController.isPlaying
    readonly property real level: AudioLevels.active ? AudioLevels.level : 0
    // swell: set on each AudioLevels frame (15 fps), only when it moves by >= 0.01
    readonly property bool swells: b.live && AudioLevels.active && Kit.perfSwell && !Appearance.reduceMotion
    onSwellsChanged: if (!swells) swellShadow.scale = 1
    Connections {
        target: b.swells ? AudioLevels : null
        function onFrame() {
            const v = 1 + 0.08 * Math.min(1, AudioLevels.level * 1.6);
            if (Math.abs(v - swellShadow.scale) >= 0.004) swellShadow.scale = v;
        }
    }
    // after 30 s of silence Beat folds into a small cookie with just the play bubble; it unfolds
    // (scale + bubbles morphing back) as soon as something plays
    property bool folded: false
    readonly property bool audible: b.playing || AudioLevels.active
    onAudibleChanged: { if (audible) folded = false; else swellShadow.scale = 1; }
    Timer { interval: 30000; running: !b.audible && !b.folded; onTriggered: b.folded = true }
    readonly property real foldScale: 0.46
    implicitWidth: folded ? 236 * foldScale + 8 : 260
    implicitHeight: folded ? 236 * foldScale + 8 : 316
    Behavior on implicitWidth { NumberAnimation { duration: Appearance.animation.motion.scaled(320); easing.type: Easing.OutCubic } }
    Behavior on implicitHeight { NumberAnimation { duration: Appearance.animation.motion.scaled(320); easing.type: Easing.OutCubic } }
    HoverHandler { id: beatHover }

    // entrance pop is a separate transform: animating disc.scale directly broke its fold binding
    // (a folded Beat then drew its full-size disc, clipped by its window into a pale square)
    property real popScale: 1
    function enter() { pop.restart(); }
    function pulse() {}
    SequentialAnimation {
        id: pop
        PropertyAction { target: b; property: "popScale"; value: 0.8 }
        PropertyAction { target: b; property: "opacity"; value: 0 }
        ParallelAnimation {
            NumberAnimation { target: b; property: "opacity"; to: 1; duration: Appearance.animation.motion.effect(260); easing.type: Easing.OutCubic }
            NumberAnimation { target: b; property: "popScale"; to: 1; duration: Appearance.animation.motion.scaled(320); easing.type: Easing.OutBack; easing.overshoot: 1.4 }
        }
        ScriptAction { script: { prevB.enterAt(0); playB.enterAt(1); nextB.enterAt(2); } }
    }

    Item {
        id: disc
        width: 236; height: 236
        anchors.horizontalCenter: parent.horizontalCenter
        y: b.folded ? 4 - 236 * (1 - b.foldScale) / 2 : 4
        scale: b.folded ? b.foldScale : 1
        Behavior on scale { NumberAnimation { duration: Appearance.animation.motion.scaled(360); easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
        transform: Scale { origin.x: 118; origin.y: 118; xScale: b.popScale; yScale: b.popScale }
        Behavior on y { NumberAnimation { duration: Appearance.animation.motion.scaled(360); easing.type: Easing.OutCubic } }

        SineCookie {
            id: cookie
            visible: false
            anchors.fill: parent
            implicitSize: 236
            sides: 12
            color: Kit.c.colPrimaryContainer
            amplitude: 5
            renderPoints: 180
        }
        // the music: the cookie swells with loudness (a GPU transform; the outline is never rebuilt)
        StyledDropShadow {
            target: cookie
            id: swellShadow
            scale: 1
        }

        // record: album art in a circle, turning while it plays
        Item {
            id: record
            width: 150; height: 150
            anchors.centerIn: parent
            opacity: b.folded ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Appearance.animation.motion.effect(200) } }
            Rectangle { id: recordMask; anchors.fill: parent; radius: width / 2; visible: false }
            Item {
                anchors.fill: parent
                layer.enabled: true
                layer.effect: OpacityMask { maskSource: recordMask }
                Rectangle { anchors.fill: parent; color: Kit.c.colSecondaryContainer }
                Image {
                    id: art
                    anchors.fill: parent
                    source: b.player ? MediaIsland.artUrl : ""
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(300, 300)
                    asynchronous: true
                    cache: false
                }
            }
            // idle glyph drawn outside the masked layer (layers resample thin strokes away)
            MaterialSymbol { anchors.centerIn: parent; visible: art.status !== Image.Ready; text: "music_note"; iconSize: 60; fill: 1; color: Kit.c.colOnSecondaryContainer }
            Rectangle { // spindle
                visible: art.status === Image.Ready
                anchors.centerIn: parent
                width: 14; height: 14; radius: 7
                color: Kit.c.colPrimaryContainer
            }
            // 15 fps steps (18 deg/s); the masked art layer is static, only its transform changes: a full-rate animation would repaint the whole desktop at 60 fps
            Timer {
                interval: 66; repeat: true
                running: b.playing && b.live && art.status === Image.Ready && Kit.perfSpin && !Appearance.reduceMotion // no spinning record under Reduce motion
                onTriggered: parent.rotation = (parent.rotation + 1.2) % 360
            }
        }

        // control bubbles on the rim (date-bubble placement: lower left, bottom, lower right)
        RimBubble { id: prevB; opacity: b.folded ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Appearance.animation.motion.effect(200) } } x: 2; y: 168; shape: MaterialShape.Shape.Pentagon; glyph: "skip_previous"; fill: Kit.c.colTertiaryContainer; inkColor: Kit.c.colOnTertiaryContainer; onActivated: MprisController.previous() }
        RimBubble {
            id: playB
            x: (disc.width - 64) / 2
            y: b.folded ? (disc.height - 64) / 2 : 196
            transform: Scale {
                origin.x: 32; origin.y: 32
                xScale: b.folded ? 1.7 : 1; yScale: xScale
                Behavior on xScale { NumberAnimation { duration: Appearance.animation.motion.scaled(360); easing.type: Easing.OutBack } }
            }
            outline: 1
            Behavior on y { NumberAnimation { duration: Appearance.animation.motion.scaled(360); easing.type: Easing.OutCubic } }
            tip: b.folded ? Translation.tr("Nothing playing") : ""
            size: 64; shape: MaterialShape.Shape.Cookie9Sided; glyph: b.playing ? "pause" : "play_arrow"; fill: Kit.c.colPrimary; inkColor: Kit.c.colOnPrimary; onActivated: MprisController.togglePlaying() }
        RimBubble { id: nextB; opacity: b.folded ? 0 : 1; Behavior on opacity { NumberAnimation { duration: Appearance.animation.motion.effect(200) } } x: disc.width - 54; y: 168; shape: MaterialShape.Shape.Pentagon; glyph: "skip_next"; fill: Kit.c.colTertiaryContainer; inkColor: Kit.c.colOnTertiaryContainer; onActivated: MprisController.next() }
    }

    // track pill
    Rectangle {
        id: pill
        visible: opacity > 0
        opacity: b.folded ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Appearance.animation.motion.effect(200) } }
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: trackCol.width + 32
        height: trackCol.implicitHeight + 14
        radius: Appearance.style.radius(10) // flat label, not a pill
        color: Kit.c.colSecondaryContainer
        layer.enabled: true
        layer.effect: DropShadow { radius: 8; samples: 17; color: Kit.c.colShadow; transparentBorder: true }
        Column {
            id: trackCol
            anchors.centerIn: parent
            width: Math.min(b.width - 32, Math.max(titleText.implicitWidth, artistText.implicitWidth))
            MorphText {
                id: titleText
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: StringUtils.oneLine(b.player?.trackTitle) || MediaIsland.mediaTitle || (AudioLevels.streamApp || Translation.tr("Nothing playing"))
                renderType: Text.NativeRendering
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.DemiBold
                color: Kit.c.colOnSecondaryContainer
                elide: Text.ElideRight
            }
            KitText {
                id: artistText
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                visible: text.length > 0
                text: StringUtils.oneLine(b.player?.trackArtist)
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Kit.c.colOnSecondaryContainer
                elide: Text.ElideRight
            }
        }
    }
}
