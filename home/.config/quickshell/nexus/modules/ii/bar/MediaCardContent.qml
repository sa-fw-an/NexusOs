pragma ComponentBehavior: Bound
import qs.services
import qs.services.media
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import qs.modules.common.functions
import qs.modules.common.effects
import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Services.Mpris

/**
 * NexusOS media card content (shared by the bar's media island card and the Dashboard's Media tab).
 * Originally: NexusOS media island card. Grows out of the bar pill (geometry, radius and colour morph from the
 * pill's rectangle into the card), in the family of the desktop cookie clock and the lock screen:
 * album art clipped to the clock's sine-cookie (turning slowly like a record while playing), a tonal
 * "halo" cookie behind it whose outline breathes with the real audio spectrum (AudioLevels), M3
 * expressive shape morphs on the play button and app bubbles, colours tinted by the album art.
 *
 * Closes on: click outside (focus grab), Esc, clicking the pill again, or the pointer leaving the
 * card for a moment. Keys: Space play/pause, Left/Right seek 5 s, Up/Down volume, Esc close.
 */
Item {
    id: win

    // true while the card is on screen: drives the record spin and the elapsed-time tick
    property bool live: true
    property bool showOutputPicker: true
    property bool showStart: true // idle: the players as buttons (the Dashboard lists them by name instead)
    property alias outputMenuShown: outputMenu.shown
    property alias appsMenuShown: appsMenu.shown
    readonly property MprisPlayer player: MediaIsland.player
    readonly property bool hasMedia: MediaIsland.hasMedia
    readonly property bool streamOnly: MediaIsland.streamNamed || MediaIsland.leaving // sound without a player, or one that is just going
    // caelestia dashboard/dash/Media.qml + DMS CcEmptyState: with nothing playing, show the state and the
    // one useful action (start a player) instead of a dead transport and a 0:00 / 0:00 seek row
    readonly property bool idle: !win.hasMedia && !win.streamOnly
    implicitWidth: 440
    implicitHeight: column.implicitHeight + 36
    property bool counted: false // as a viewer, only while on screen: the Dashboard keeps its Media page
    function count(on) { if (on !== win.counted) { win.counted = on; MediaIsland.viewers += on ? 1 : -1; } }
    onVisibleChanged: win.count(win.visible)
    Component.onCompleted: win.count(win.visible)
    Component.onDestruction: win.count(false)

    // ---- colours: tinted by the album art ------------------------------------------------------
    ColorQuantizer {
        id: quantizer
        source: MediaIsland.artSource
        depth: 2 // 4 colours; the most saturated one tints the card
        rescaleSize: 24
    }
    // the art's dominant colour, re-toned for the current light/dark scheme (grey art -> theme colours)
    readonly property bool hasArt: MediaIsland.artSource !== "" && quantizer.colors.length > 0
    readonly property color artColor: {
        if (!win.hasArt) return Appearance.colors.colPrimaryContainer;
        let best = quantizer.colors[0];
        for (const c of quantizer.colors) {
            const score = c.hslSaturation * (1 - Math.abs(c.hslLightness - 0.5));
            if (score > best.hslSaturation * (1 - Math.abs(best.hslLightness - 0.5))) best = c;
        }
        return best;
    }
    readonly property bool artColorful: win.hasArt && win.artColor.hslSaturation > 0.12
    readonly property bool dark: Appearance.m3colors.darkmode
    readonly property real artHue: Math.max(0, win.artColor.hslHue)
    readonly property real artSat: Math.min(0.75, Math.max(0.35, win.artColor.hslSaturation))
    property color colCard: win.artColorful
        ? ColorUtils.mix(Appearance.m3colors.m3surfaceContainer, Qt.hsla(win.artHue, win.artSat * 0.6, win.dark ? 0.22 : 0.88, 1), 0.82)
        : Appearance.m3colors.m3surfaceContainer
    property color colAccent: win.artColorful ? Qt.hsla(win.artHue, win.artSat, win.dark ? 0.78 : 0.38, 1) : Appearance.colors.colPrimary
    readonly property color colOnAccent: win.artColorful ? Qt.hsla(win.artHue, win.artSat * 0.8, win.dark ? 0.16 : 0.97, 1) : Appearance.colors.colOnPrimary
    property color colHalo: win.artColorful ? Qt.hsla(win.artHue, win.artSat * 0.6, win.dark ? 0.40 : 0.78, 1) : Appearance.colors.colPrimaryContainer
    Behavior on colCard { CAnim { baseDuration: Appearance.animation.motion.slowEffects } }
    Behavior on colAccent { CAnim { baseDuration: Appearance.animation.motion.slowEffects } }
    Behavior on colHalo { CAnim { baseDuration: Appearance.animation.motion.slowEffects } }
    readonly property color colText: Appearance.colors.colOnLayer2
    readonly property color colSub: Appearance.colors.colOnSurfaceVariant
    readonly property color colHover: ColorUtils.transparentize(Appearance.colors.colOnLayer2, 0.92)
    readonly property color colPress: ColorUtils.transparentize(Appearance.colors.colOnLayer2, 0.84)

    // spacing scale: 16 outer padding, 12 between blocks, 8 inside a block
    ColumnLayout {
        id: column
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: Appearance.spacing.l
        }
        spacing: Appearance.spacing.m

        // -- player tabs: only when there is a choice --
        Flow {
            Layout.fillWidth: true
            visible: win.hasMedia && MediaIsland.players.length > 1
            spacing: Appearance.spacing.s
            Repeater {
                model: MediaIsland.players
                delegate: PlayerBubble {}
            }
        }

        // -- art + info --
        RowLayout {
            Layout.fillWidth: true
            spacing: Appearance.spacing.l

            Disc {
                Layout.alignment: Qt.AlignVCenter
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    color: win.colText
                    text: win.hasMedia || win.streamOnly ? MediaIsland.songTitle : Translation.tr("Nothing playing")
                    font {
                        family: Appearance.font.family.title
                        pixelSize: Appearance.font.pixelSize.larger
                        variableAxes: Appearance.font.variableAxes.title
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    Layout.topMargin: Appearance.spacing.xxs
                    elide: Text.ElideRight
                    color: win.colSub
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    text: win.hasMedia ? (MediaIsland.mediaArtist || Translation.tr("Unknown artist"))
                        : win.streamOnly ? Translation.tr("Playing audio")
                        : !win.showStart ? Translation.tr("Choose something below")
                        : win.launchableApps.length > 0 ? Translation.tr("Start a player") : Translation.tr("No music app found")
                }
                RowLayout { // source label (the player), instead of a lonely tab
                    Layout.topMargin: Appearance.spacing.s
                    visible: win.hasMedia && MediaIsland.players.length <= 1 || win.streamOnly
                    spacing: Appearance.spacing.s
                    Rectangle {
                        implicitWidth: 6
                        implicitHeight: 6
                        radius: 3
                        color: (win.player?.isPlaying ?? AudioLevels.flowing) ? win.colAccent : Appearance.colors.colOutline
                    }
                    StyledText {
                        text: win.hasMedia ? MediaIsland.playerName(win.player) : MediaIsland.streamNamed ? AudioLevels.streamApp : ""
                        color: win.colSub
                        font.pixelSize: Appearance.font.pixelSize.smaller
                    }
                }

                Row { // idle state: start a player right here. caelestia dashboard Media: a fixed button row: 
                    // one row, never wrapping: icon and name while they fit (the first ones), else the icon with the name as a tooltip
                    Layout.topMargin: Appearance.spacing.s
                    visible: win.showStart && win.idle && win.launchableApps.length > 0
                    id: startRow
                    spacing: Appearance.spacing.s
                    readonly property var apps: win.launchableApps.slice(0, 4)
                    readonly property bool named: startRow.apps.length <= 3 && startNames.advanceWidth + startRow.apps.length * 44 + (startRow.apps.length - 1) * startRow.spacing <= startRow.parent.width
                    TextMetrics { id: startNames; font.family: Appearance.font.family.main; font.pixelSize: Appearance.font.pixelSize.smallie; text: startRow.apps.map(a => a.name).join("") }
                    Repeater {
                        model: startRow.apps
                        delegate: Rectangle {
                            id: startApp
                            required property var modelData
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: Translation.tr("Open %1").arg(startApp.modelData.name)
                            Accessible.onPressAction: startApp.act()
                            Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { startApp.act(); event.accepted = true; } }
                            FocusRing { show: startApp.activeFocus }
                            function act() { MediaIsland.launch(startApp.modelData); }
                            implicitHeight: Appearance.sizes.controlHeight
                            implicitWidth: startRow.named ? startIcon.width + startName.implicitWidth + 22 : Appearance.sizes.controlHeight
                            radius: Appearance.rounding.verysmall
                            color: startMouse.containsPress ? Appearance.colors.colSecondaryContainerActive
                                : startMouse.containsMouse ? Appearance.colors.colSecondaryContainerHover : Appearance.colors.colSecondaryContainer
                            Behavior on color { CAnim { baseDuration: Appearance.animation.motion.fastEffects } }
                            MaterialSymbol {
                                id: startIcon
                                anchors.verticalCenter: parent.verticalCenter
                                x: startRow.named ? 8 : (parent.width - width) / 2
                                text: startApp.modelData.icon
                                fill: 1
                                iconSize: 20
                                color: Appearance.colors.colOnSecondaryContainer
                            }
                            StyledText {
                                id: startName
                                visible: startRow.named
                                anchors.verticalCenter: parent.verticalCenter
                                x: startIcon.x + startIcon.width + 4
                                text: startApp.modelData.name
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                color: Appearance.colors.colOnSecondaryContainer
                            }
                            MouseArea {
                                id: startMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: startApp.act()
                            }
                            PopupToolTip { extraVisibleCondition: startMouse.containsMouse && !startRow.named; text: Translation.tr("Open %1").arg(startApp.modelData.name) }
                        }
                    }
                }

                RowLayout { // transport: prev / play / next share one centre line and 40 px hit areas
                    Layout.topMargin: Appearance.spacing.m
                    spacing: Appearance.spacing.s
                    visible: !win.idle
                    enabled: win.hasMedia
                    opacity: enabled ? 1 : 0.4

                    IconBtn {
                        Layout.alignment: Qt.AlignVCenter
                        icon: "skip_previous"
                        iconPx: 30
                        enabled: win.player?.canGoPrevious ?? false
                        onClicked: MprisController.previous()
                    }
                    PlayButton {
                        Layout.alignment: Qt.AlignVCenter
                    }
                    IconBtn {
                        Layout.alignment: Qt.AlignVCenter
                        icon: "skip_next"
                        iconPx: 30
                        enabled: win.player?.canGoNext ?? false
                        onClicked: MprisController.next()
                    }
                }
            }
        }

        // -- seek --
        ColumnLayout {
            Layout.fillWidth: true
            visible: !win.idle
            spacing: Appearance.spacing.xs
            enabled: win.hasMedia && (win.player?.canSeek ?? false) && seek.length > 0
            opacity: win.hasMedia ? 1 : 0.4
            FlatSlider {
                id: seek
                readonly property real length: MprisController.lengthOf(win.player)
                Accessible.name: Translation.tr("Position")
                Layout.fillWidth: true
                LayoutMirroring.enabled: false // time runs left to right even in RTL
                owner: win.player
                target: seek.length > 0 ? win.player.position / seek.length : 0
                onCommit: v => MediaIsland.seekTo(v * seek.length)
            }
            RowLayout { // times line up with the ends of the track (inset by half a thumb)
                Layout.fillWidth: true
                Layout.leftMargin: seek.knob / 2
                Layout.rightMargin: seek.knob / 2
                StyledText {
                    text: MediaIsland.formatTime(seek.pressed ? seek.dragValue * seek.length : (win.player?.position ?? 0))
                    color: win.colSub
                    font.family: Appearance.font.family.numbers
                    font.pixelSize: Appearance.font.pixelSize.smaller
                }
                Item { Layout.fillWidth: true }
                StyledText {
                    text: seek.length > 0 || !win.hasMedia ? MediaIsland.formatTime(seek.length) : ""
                    color: win.colSub
                    font.family: Appearance.font.family.numbers
                    font.pixelSize: Appearance.font.pixelSize.smaller
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Appearance.colors.colSeparator
        }

        // -- volume, output, more --
        RowLayout {
            Layout.fillWidth: true
            spacing: Appearance.spacing.s
            IconBtn {
                size: 32
                iconPx: 20
                enabled: MediaIsland.canVolume
                icon: MediaIsland.muted ? "volume_off" : MediaIsland.volume < 0.34 ? "volume_mute" : MediaIsland.volume < 0.67 ? "volume_down" : "volume_up"
                onClicked: MediaIsland.toggleMute()
            }
            FlatSlider {
                Layout.fillWidth: true
                continuous: true
                Accessible.name: Translation.tr("Volume")
                enabled: MediaIsland.canVolume
                owner: MediaIsland.playerVolume ? win.player : Audio.sink
                target: MediaIsland.volume
                onCommit: v => MediaIsland.setVolume(v >= 1 ? Math.max(1, MediaIsland.volume) : v) // the end of the slider does not turn a louder one down
            }
            StyledText {
                Layout.preferredWidth: Appearance.room(38)
                horizontalAlignment: Text.AlignRight
                text: `${Math.round(MediaIsland.volume * 100)}%`
                color: win.colSub
                font.family: Appearance.font.family.numbers
                font.pixelSize: Appearance.font.pixelSize.smaller
            }
            OutputButton {
                id: outputButton
                visible: win.showOutputPicker // the Dashboard tab has its own Output card
                Layout.leftMargin: Appearance.spacing.xs
            }
            IconBtn {
                id: moreButton
                size: 32
                iconPx: 20
                icon: "more_horiz"
                visible: win.launchableApps.length > 0 && !win.idle // idle: the apps are inline above
                toggled: appsMenu.shown
                onClicked: { outputMenu.shown = false; appsMenu.shown = !appsMenu.shown; }
            }
        }
    }

    // music apps that aren't already the one playing (overflow menu, max 3)
    readonly property var launchableApps: {
        const playing = (MediaIsland.playerName(win.player) + " " + (win.player?.desktopEntry ?? "")).toLowerCase();
        return MediaIsland.apps.filter(a => !(win.hasMedia && (playing.includes(a.id) || playing.includes(a.bin) || (a.id === "ytmusic" && /youtube music/.test(MediaIsland.songTitle.toLowerCase())))));
    }
    Rectangle { // music apps overflow menu (a plain object: hot reload cannot add new inline types)
        id: appsMenu
        property bool shown: false
        readonly property point anchorPos: { void [appsMenu.shown, column.height]; return moreButton.mapToItem(win, 0, 0); } // where the button is now: a second player moves everything down
        width: 200
        height: appsMenuCol.implicitHeight + 12
        x: Math.min(win.width - width - 12, anchorPos.x + moreButton.width - width)
        y: anchorPos.y - height - 8 + (1 - opacity) * 8
        radius: Appearance.rounding.card
        color: Appearance.m3colors.m3surfaceContainerHigh
        border.width: 1
        border.color: Appearance.colors.colCardBorder
        opacity: shown ? 1 : 0
        visible: opacity > 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        ColumnLayout {
            id: appsMenuCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
            spacing: Appearance.spacing.xxs
            StyledText {
                Layout.leftMargin: Appearance.spacing.s
                Layout.topMargin: Appearance.spacing.xs
                Layout.bottomMargin: Appearance.spacing.xxs
                text: Translation.tr("Open a music app")
                color: win.colSub
                font.pixelSize: Appearance.font.pixelSize.smallest
            }
            Repeater {
                model: win.launchableApps
                delegate: Rectangle {
                    id: appRow
                    required property var modelData
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: appRow.modelData.name
                    Accessible.onPressAction: appRow.act()
                    Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { appRow.act(); event.accepted = true; } }
                    FocusRing { show: appRow.activeFocus }
                    function act() { appsMenu.shown = false; MediaIsland.launch(appRow.modelData); }
                    Layout.fillWidth: true
                    implicitHeight: 34
                    radius: Appearance.rounding.verysmall // a menu row, not a pill
                    color: appMouse.containsPress ? win.colPress : appMouse.containsMouse ? win.colHover : "transparent"
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Appearance.spacing.s
                        anchors.rightMargin: Appearance.spacing.m
                        spacing: Appearance.spacing.s
                        MaterialSymbol {
                            text: appRow.modelData.icon
                            fill: 1
                            iconSize: 18
                            color: win.colAccent
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: appRow.modelData.name
                            elide: Text.ElideRight // long app names stay inside the menu row
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: win.colText
                        }
                    }
                    MouseArea {
                        id: appMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: appRow.act()
                    }
                }
            }
        }
    }

    // output picker, floating above its button
    OutputMenu {
        id: outputMenu
    }

    Timer { // keep the elapsed time ticking
        running: win.live && (win.player?.isPlaying ?? false)
        interval: 1000
        repeat: true
        triggeredOnStart: true
        onTriggered: win.player?.positionChanged()
    }

    
    // components
    

    // Album art clipped to the clock's sine cookie, on a tonal halo that breathes with the audio.
    // ---- output device naming: "Remote Desktop", "Speakers", "HDMI", "Headphones", "Bluetooth" -------
    function deviceKind(node) {
        const n = (node?.name ?? "").toLowerCase(), d = (node?.description ?? "").toLowerCase();
        const ff = (node?.properties?.["device.form_factor"] ?? "").toLowerCase();
        if (n.includes("rdp") || d === "remote") return "rdp";
        if (n.startsWith("bluez") || (node?.properties?.["device.api"] ?? "") === "bluez5") return "bt";
        if (ff === "headphone" || ff === "headset" || n.includes("headphone") || n.includes("headset")) return "phones";
        // Intel AVS gives both codecs the same description ("Built-in Audio Stereo"); the ALSA card
        // name tells them apart ("AVS HD-Audio" / "AVS HDMI")
        const card = (node?.properties?.["api.alsa.card.name"] ?? "").toLowerCase();
        if (n.includes("hdmi") || d.includes("hdmi") || n.includes("displayport") || card.includes("hdmi") || card.includes("displayport")) return "hdmi";
        if (ff === "internal" || n.includes("alsa_output") || n.includes("speaker")) return "speakers";
        return "other";
    }
    function deviceIcon(node) {
        return ({ rdp: "cast", bt: "bluetooth", phones: "headphones", hdmi: "tv", speakers: "speaker", other: "volume_up" })[win.deviceKind(node)];
    }
    function deviceName(node) {
        if (!node) return "";
        const k = win.deviceKind(node);
        let name = ({ rdp: Translation.tr("Remote desktop"), phones: Translation.tr("Headphones"), hdmi: "HDMI", speakers: Translation.tr("Speakers") })[k]
            ?? (node.nickname || node.description || node.name);
        if (k === "bt") name = node.description || Translation.tr("Bluetooth");
        // two devices of the same kind: number them in list order
        const same = Audio.outputDevices.filter(x => win.deviceKind(x) === k);
        const uniq = same.filter((x, i) => same.findIndex(y => y.name === x.name) === i);
        const idx = uniq.findIndex(x => x.name === node.name);
        if (uniq.length <= 1) return name;
        // still two of a kind: say which (macOS Sound lists "Speakers · HDMI"), else number them
        const extra = node.properties?.["api.alsa.card.name"] || node.nickname || "";
        const extras = uniq.map(x => x.properties?.["api.alsa.card.name"] || x.nickname || "");
        return extra && extras.filter(e => e === extra).length === 1 ? `${name} · ${extra}` : idx > 0 ? `${name} ${idx + 1}` : name;
    }

    // low-passed loudness (0..1) for the halo's breathing; follows the shared cava frames (15 fps)
    property real lvl: 0
    Connections {
        target: AudioLevels
        enabled: win.live && !Appearance.reduceMotion
        function onFrame() { win.lvl += (Math.min(1, AudioLevels.level * 1.8) - win.lvl) * 0.35; }
        function onActiveChanged() { if (!AudioLevels.active) win.lvl = 0; }
    }

    // Album art clipped to the clock's sine cookie, inside a thin cookie ring that breathes with
    // the music (scale only: the path is built once, so a frame costs a transform, not a re-tessellation).
    component Disc: Item {
        id: disc
        readonly property int sides: Config.options.background.widgets.clock.cookie.sides > 2 ? Config.options.background.widgets.clock.cookie.sides : 12
        readonly property real artSize: 120
        readonly property real ringR: disc.artSize / 2 + 10
        implicitWidth: Math.ceil((disc.ringR + 3) * 2 * 1.06) + 2
        implicitHeight: implicitWidth

        Shape {
            id: halo
            anchors.centerIn: parent
            width: disc.ringR * 2 + 6
            height: width
            preferredRendererType: Shape.CurveRenderer
            scale: 1 + 0.06 * win.lvl
            ShapePath {
                fillColor: "transparent"
                strokeColor: ColorUtils.transparentize(win.colAccent, 0.6)
                strokeWidth: 2
                joinStyle: ShapePath.RoundJoin
                PathPolyline {
                    path: {
                        const c = halo.width / 2, amp = 2.2, pts = [];
                        for (let i = 0; i <= 168; i++) {
                            const th = (i / 168) * 2 * Math.PI;
                            const r = disc.ringR + amp * Math.sin(disc.sides * th);
                            pts.push(Qt.point(c + Math.sin(th) * r, c - Math.cos(th) * r));
                        }
                        return pts;
                    }
                }
            }
        }

        // the record: art (or a tonal placeholder) in the clock's cookie, turning while playing
        Item {
            id: record
            anchors.centerIn: parent
            width: disc.artSize
            height: disc.artSize

            // turns like a record while sound flows, stepped by the cava frames (no extra 60 fps loop)
            Connections {
                target: AudioLevels
                enabled: win.live && !Appearance.reduceMotion && (win.player?.isPlaying ?? AudioLevels.flowing)
                function onFrame() { record.rotation = (record.rotation + 0.5) % 360; } // 15 fps -> 7.5 deg/s
            }

            SineCookie {
                id: cookieMask
                anchors.fill: parent
                implicitSize: disc.artSize
                sides: disc.sides
                amplitude: disc.artSize / 52
                color: Appearance.colors.colOnLayer0 // mask only (opaque = shown)
                visible: false
                layer.enabled: true
            }
            SineCookie { // placeholder / backdrop while art loads
                anchors.fill: parent
                implicitSize: disc.artSize
                sides: disc.sides
                amplitude: disc.artSize / 52
                color: Appearance.colors.colSecondaryContainer
                visible: art.status !== Image.Ready
            }
            MaterialSymbol {
                anchors.centerIn: parent
                visible: art.status !== Image.Ready
                text: win.streamOnly ? "graphic_eq" : "music_note"
                fill: 1
                iconSize: 44
                color: Appearance.colors.colOnSecondaryContainer
            }
            Image {
                id: art
                anchors.fill: parent
                source: MediaIsland.artSource
                sourceSize.width: disc.artSize * 2
                sourceSize.height: disc.artSize * 2
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                visible: false
            }
            OpacityMask {
                anchors.fill: parent
                visible: art.status === Image.Ready
                source: art
                maskSource: cookieMask
            }
        }
    }

    component PlayerBubble: Rectangle {
        id: bubble
        required property var modelData
        readonly property bool current: bubble.modelData ? bubble.modelData === win.player : true
        activeFocusOnTab: !!bubble.modelData
        Accessible.role: Accessible.RadioButton
        Accessible.name: bubbleName.text
        Accessible.checked: bubble.current
        Accessible.onPressAction: bubble.act()
        Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { bubble.act(); event.accepted = true; } }
        FocusRing { show: bubble.activeFocus }
        function act() { if (bubble.modelData) MprisController.setActivePlayer(bubble.modelData); }
        readonly property bool playing: bubble.modelData ? bubble.modelData.isPlaying : AudioLevels.flowing
        implicitHeight: 26
        implicitWidth: bubbleRow.implicitWidth + 22
        radius: Appearance.rounding.verysmall // flat box, not a pill
        color: bubble.current ? ColorUtils.transparentize(win.colAccent, 0.8) : bubbleMouse.containsPress ? win.colPress : bubbleMouse.containsMouse ? win.colHover : "transparent"
        border.width: bubble.current ? 0 : 1
        border.color: Appearance.colors.colOutlineVariant
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
        RowLayout {
            id: bubbleRow
            anchors.centerIn: parent
            spacing: Appearance.spacing.s
            Rectangle {
                implicitWidth: 6
                implicitHeight: 6
                radius: 3
                color: bubble.playing ? win.colAccent : Appearance.colors.colOutline
            }
            StyledText {
                id: bubbleName
                text: bubble.modelData ? MediaIsland.playerName(bubble.modelData) : (AudioLevels.streamApp || Translation.tr("No player"))
                Layout.maximumWidth: 160 // a long player name elides instead of widening the bubble
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: bubble.current ? win.colAccent : win.colSub
            }
        }
        MouseArea {
            id: bubbleMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: bubble.modelData ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: bubble.act()
        }
        PopupToolTip { // which track each tab is (two "Brave" tabs looked the same)
            extraVisibleCondition: bubbleMouse.containsMouse && !!bubble.modelData && (bubble.modelData?.trackTitle ?? "") !== ""
            text: (bubble.modelData?.trackTitle ?? "") + ((bubble.modelData?.trackArtist ?? "") ? " – " + bubble.modelData.trackArtist : "")
        }
    }

    component IconBtn: Item {
        id: btn
        property string icon
        property real size: 40
        property real iconPx: Math.round(btn.size * 0.6)
        property bool toggled: false
        property string tip: ({ skip_previous: Translation.tr("Previous"), skip_next: Translation.tr("Next"), more_horiz: Translation.tr("More") })[btn.icon]
            ?? (btn.icon.startsWith("volume_") ? (MediaIsland.muted ? Translation.tr("Unmute") : Translation.tr("Mute")) : "")
        signal clicked()
        Accessible.role: Accessible.Button
        Accessible.name: btn.tip
        Accessible.onPressAction: btn.clicked()
        activeFocusOnTab: btn.enabled
        Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { btn.clicked(); event.accepted = true; } }
        FocusRing { show: btn.activeFocus }
        implicitWidth: size
        implicitHeight: size
        opacity: enabled ? 1 : 0.4
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: btnMouse.containsPress ? ColorUtils.transparentize(win.colText, 0.84) : (btnMouse.containsMouse || btn.toggled) ? win.colHover : "transparent"
            Behavior on color { CAnim { baseDuration: Appearance.animation.motion.fastEffects } }
        }
        MaterialSymbol {
            anchors.centerIn: parent
            text: btn.icon
            fill: 1
            iconSize: btn.iconPx
            color: Appearance.colors.colOnSurface
        }
        MouseArea {
            id: btnMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }

    // Play / pause: a circle that morphs into a cookie while playing (M3 expressive spatial morph).
    component PlayButton: Item {
        id: play
        readonly property bool playing: win.player?.isPlaying ?? false
        Accessible.role: Accessible.Button
        Accessible.name: play.playing ? Translation.tr("Pause") : Translation.tr("Play")
        Accessible.onPressAction: MprisController.togglePlaying()
        activeFocusOnTab: true
        Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { MprisController.togglePlaying(); event.accepted = true; } }
        FocusRing { show: play.activeFocus }
        implicitWidth: 56
        implicitHeight: 56
        MaterialShape {
            anchors.centerIn: parent
            implicitSize: 56
            shape: play.playing ? MaterialShape.Shape.Cookie7Sided : MaterialShape.Shape.Circle
            color: playMouse.containsPress ? ColorUtils.mix(win.colAccent, win.colOnAccent, 0.8) : playMouse.containsMouse ? ColorUtils.mix(win.colAccent, win.colOnAccent, 0.9) : win.colAccent
            Behavior on color { CAnim { baseDuration: Appearance.animation.motion.fastEffects } }
        }
        MaterialSymbol {
            anchors.centerIn: parent
            text: play.playing ? "pause" : "play_arrow"
            fill: 1
            iconSize: 30
            color: win.colOnAccent
        }
        MouseArea {
            id: playMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: MprisController.togglePlaying()
        }
    }

    // The Settings slider: StyledSlider XS with the cookie thumb (as SettingsSliderRow), in the card's art tint.
    // `target` follows the player while the thumb is not held; `commit(v)` fires on release (and while
    // dragging when `continuous`), plus on wheel / keys.
    component FlatSlider: StyledSlider {
        id: slider
        property real target: 0
        property bool continuous: false
        readonly property real dragValue: slider.position
        readonly property real knob: 22
        signal commit(real v)
        from: 0
        to: 1
        live: false
        configuration: StyledSlider.Configuration.XS
        stopIndicatorValues: []
        highlightColor: win.colAccent
        trackColor: ColorUtils.transparentize(win.colText, 0.85)
        handleColor: "transparent" // cookie thumb below (clock family), as SettingsSliderRow
        opacity: enabled ? 1 : 0.5
        Binding on value {
            when: !slider.pressed
            value: Math.max(0, Math.min(1, slider.target))
            restoreMode: Binding.RestoreNone
        }
        property var owner: null // whose value it is. It goes while the slider is held (the player quits): the hand must not land on the next one
        property bool stale: false
        onOwnerChanged: if (slider.pressed) slider.stale = true
        onMoved: if (!slider.stale && (slider.continuous || !slider.pressed)) slider.commit(slider.position)
        onPressedChanged: {
            if (!slider.pressed && !slider.stale) slider.commit(slider.position);
            slider.stale = false;
        }
        MaterialShape {
            shape: MaterialShape.Shape.Cookie9Sided
            implicitSize: slider.pressed ? 26 : 22
            color: win.colAccent
            x: slider.leftPadding + slider.shownPosition * slider.effectiveDraggingWidth - width / 2
            y: (slider.height - height) / 2
            rotation: slider.shownPosition * 120
            Behavior on implicitSize {
                Anim { type: Anim.StandardSmall }
            }
        }
    }

    component OutputButton: Rectangle {
        id: out
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: `${Translation.tr("Output")}, ${outName.text}`
        Accessible.onPressAction: out.act()
        Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { out.act(); event.accepted = true; } }
        FocusRing { show: out.activeFocus }
        function act() { appsMenu.shown = false; outputMenu.shown = !outputMenu.shown; }
        implicitHeight: Appearance.sizes.controlHeight - 2
        implicitWidth: Math.min(170, outRow.implicitWidth + 24)
        radius: Appearance.rounding.verysmall // a Settings combo box, not a pill
        color: outputMenu.shown ? (outMouse.containsPress ? Appearance.colors.colSecondaryContainerActive : Appearance.colors.colSecondaryContainer) : outMouse.containsPress ? win.colPress : outMouse.containsMouse ? win.colHover : "transparent"
        border.width: outputMenu.shown ? 0 : 1
        border.color: Qt.alpha(Appearance.colors.colOutlineVariant, 0.9)
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
        RowLayout {
            id: outRow
            anchors.fill: parent
            anchors.leftMargin: Appearance.spacing.s
            anchors.rightMargin: Appearance.spacing.s
            spacing: Appearance.spacing.s
            MaterialSymbol {
                text: win.deviceIcon(Audio.sink)
                fill: 1
                iconSize: 18
                color: win.colText
            }
            StyledText {
                Layout.fillWidth: true
                id: outName
                Layout.maximumWidth: 120
                elide: Text.ElideRight
                text: Audio.sink ? win.deviceName(Audio.sink) : Translation.tr("Output")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: win.colText
            }
            MaterialSymbol {
                text: "expand_more"
                iconSize: 18
                color: win.colSub
                rotation: outputMenu.shown ? 180 : 0
                Behavior on rotation {
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
            }
        }
        MouseArea {
            id: outMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: out.act()
        }
    }

    component OutputMenu: Rectangle {
        id: menu
        property bool shown: false
        readonly property point anchorPos: { void [menu.shown, column.height]; return outputButton.mapToItem(win, 0, 0); }
        width: 240
        height: menuCol.implicitHeight + 12
        x: Math.min(win.width - width - 12, anchorPos.x + outputButton.width - width)
        y: anchorPos.y - height - 6 + (1 - opacity) * 8
        radius: Appearance.rounding.card
        color: Appearance.m3colors.m3surfaceContainerHigh
        border.width: 1
        border.color: Appearance.colors.colCardBorder
        opacity: shown ? 1 : 0
        visible: opacity > 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        ColumnLayout {
            id: menuCol
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: Appearance.spacing.s
            }
            spacing: Appearance.spacing.xxs
            Repeater {
                model: Audio.outputDevices
                delegate: Rectangle {
                    id: dev
                    required property var modelData
                    readonly property bool current: Audio.sink === dev.modelData
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: win.deviceName(dev.modelData)
                    Accessible.onPressAction: dev.act()
                    Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { dev.act(); event.accepted = true; } }
                    FocusRing { show: dev.activeFocus }
                    function act() { Audio.setDefaultSink(dev.modelData); menu.shown = false; }
                    Layout.fillWidth: true
                    implicitHeight: 34
                    radius: Appearance.rounding.verysmall // a menu row, not a pill
                    color: dev.current ? Appearance.colors.colCurrent : devMouse.containsPress ? win.colPress : devMouse.containsMouse ? win.colHover : "transparent"
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Appearance.spacing.m
                        anchors.rightMargin: Appearance.spacing.m
                        spacing: Appearance.spacing.s
                        MaterialSymbol {
                            text: dev.current ? "check" : win.deviceIcon(dev.modelData)
                            iconSize: 18
                            color: dev.current ? Appearance.colors.colCurrentIcon : win.colSub
                        }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: win.deviceName(dev.modelData)
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.weight: dev.current ? Font.Medium : Font.Normal
                            color: dev.current ? Appearance.colors.colOnCurrent : win.colText
                        }
                    }
                    MouseArea {
                        id: devMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: dev.act()
                    }
                }
            }
        }
    }
}
