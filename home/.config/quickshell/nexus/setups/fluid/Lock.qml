// From caelestia-dots/shell, modules/lock (LockSurface.qml, Content.qml, Center.qml, center/*, Fetch.qml, Media.qml, Resources.qml,
// WeatherInfo.qml, NotifDock.qml), GPL-3.0.
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import qs.services
import qs.services.core
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.widgets.shake
import qs.modules.ii.lock
import "../shapes/faces" as Shapes

// A padlock drops in, turns, and opens into a panel: weather, the computer and the song on the left, the time and the password
// in the middle, gauges and notifications on the right.
Item {
    id: root
    required property LockState lock
    readonly property Item field: pill
    readonly property Item clock: hours
    readonly property Item power: powerKey

    readonly property var m3: Appearance.m3colors
    readonly property real k: Math.min(1.35, Math.max(0.62, Math.min(height / 1080, width / 1920)))
    function u(v: real): int { return Math.round(v * root.k); }
    readonly property bool wide: root.lock.here
    readonly property int panelH: root.wide ? u(756) : u(330)
    readonly property int panelW: root.wide ? u(1344) : u(560)

    // 0..0.4 of the entrance: the padlock; the rest: the panel grows out of it. Leaving is the way back.
    readonly property real drop: Math.min(1, root.lock.enter / 0.38)
    readonly property real dropped: 1 - Math.pow(1 - root.drop, 3)
    readonly property real opening: Math.max(0, Math.min(1, (root.lock.enter - 0.34) / 0.66))
    readonly property real grown: (1 - Math.pow(1 - root.opening, 4)) * (1 - Math.min(1, root.lock.leave * 1.25) * Math.min(1, root.lock.leave * 1.25))

    component Word: StyledText { shouldUseNumberFont: false; color: root.m3.m3onSurface; elide: Text.ElideRight; textFormat: Text.PlainText }
    component Sheet: Rectangle { color: root.m3.m3surfaceContainer; radius: root.u(16) }

    Rectangle {
        id: panel
        readonly property int side: root.u(170)
        anchors.centerIn: parent
        width: side + (root.panelW - side) * root.grown
        height: side + (root.panelH - side) * root.grown
        radius: side / 4 + (root.u(42) - side / 4) * root.grown
        color: root.m3.m3surface
        scale: root.dropped * (1 - 0.3 * Math.max(0, root.lock.leave - 0.7) / 0.3)
        rotation: 180 * (1 - root.dropped)
        opacity: 1 - Math.max(0, root.lock.leave - 0.6) / 0.4
        layer.enabled: root.lock.enter < 1 || root.lock.leaving
        RectangularShadow { z: -1; anchors.fill: parent; radius: parent.radius; blur: 40; offset.y: 6; color: Qt.rgba(0, 0, 0, 0.35) }
        MaterialSymbol {
            anchors.centerIn: parent
            text: "lock"
            fill: 1
            iconSize: root.u(104)
            opacity: 1 - Math.min(1, root.grown * 2.5)
            visible: opacity > 0
        }

        Item {
            id: inside
            anchors.centerIn: parent
            width: root.panelW - root.u(44)
            height: root.panelH - root.u(44)
            scale: 0.6 + 0.4 * root.grown
            opacity: Math.max(0, root.grown * 1.6 - 0.6)
            visible: opacity > 0

            // ---- left
            Column {
                id: left
                visible: root.wide
                width: (parent.width - middle.width - root.u(64)) / 2
                height: parent.height
                spacing: root.u(12)

                Sheet {
                    id: sky
                    visible: root.lock.weather !== null
                    width: parent.width
                    height: root.u(150)
                    topLeftRadius: root.u(32)
                    topRightRadius: root.u(28)
                    Column {
                        anchors.centerIn: parent
                        width: parent.width - root.u(40)
                        spacing: root.u(2)
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: root.u(14)
                            Word { anchors.verticalCenter: parent.verticalCenter; text: root.lock.weather?.temp ?? ""; color: root.m3.m3primary; font { pixelSize: root.u(52); weight: Font.DemiBold } }
                            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: root.lock.weather?.icon ?? ""; iconSize: root.u(52); color: root.m3.m3secondary }
                        }
                        Word { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: root.lock.weather?.text ?? ""; color: root.m3.m3onSurfaceVariant; font.pixelSize: root.u(17) }
                    }
                }

                Sheet {
                    id: fetch
                    width: parent.width
                    height: root.u(226)
                    component Mono: Text { color: root.m3.m3onSurface; font { family: Appearance.font.family.monospace; pixelSize: root.u(15) } elide: Text.ElideRight; textFormat: Text.PlainText }
                    Row {
                        x: root.u(22); y: root.u(20)
                        spacing: root.u(12)
                        Rectangle {
                            width: root.u(34); height: root.u(34); radius: root.u(11)
                            color: root.m3.m3primary
                            Mono { anchors.centerIn: parent; text: ">"; color: root.m3.m3onPrimary; font.bold: true }
                        }
                        Mono { anchors.verticalCenter: parent.verticalCenter; text: "nexusfetch" }
                    }
                    Column {
                        x: root.u(22); y: root.u(68)
                        width: parent.width - 2 * x
                        spacing: root.u(7)
                        Repeater {
                            model: ["OS  : " + SystemInfo.distroName, "USER: " + root.lock.user, "UP  : " + DateTime.uptime, "KEYS: " + root.lock.layout]
                            Mono { required property string modelData; width: parent.width; text: modelData }
                        }
                    }
                    Row {
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: root.u(18) }
                        spacing: root.u(14)
                        Repeater {
                            model: [root.m3.m3primary, root.m3.m3secondary, root.m3.m3tertiary, root.m3.m3error, root.m3.m3primaryContainer, root.m3.m3secondaryContainer, root.m3.m3tertiaryContainer]
                            Rectangle { required property color modelData; width: root.u(26); height: width; radius: root.u(9); color: modelData }
                        }
                    }
                }

                Sheet {
                    id: song
                    width: parent.width
                    height: parent.height - y
                    radius: root.u(28)
                    bottomLeftRadius: root.u(32)
                    readonly property var media: root.lock.media
                    Rectangle { id: songShape; anchors.fill: parent; color: parent.color; radius: parent.radius; bottomLeftRadius: parent.bottomLeftRadius; layer.enabled: true }
                    Shapes.Masked {
                        id: art
                        anchors.fill: parent
                        visible: picture.status === Image.Ready
                        mask: songShape
                        Image { id: picture; anchors.fill: parent; source: song.media?.art ?? ""; sourceSize: Qt.size(song.width, song.width); fillMode: Image.PreserveAspectCrop; asynchronous: true }
                        Rectangle { anchors.fill: parent; color: Qt.alpha(root.m3.m3surface, 0.74) }
                    }
                    Column {
                        anchors.centerIn: parent
                        width: parent.width - root.u(48)
                        spacing: root.u(4)
                        MaterialSymbol { visible: !song.media; anchors.horizontalCenter: parent.horizontalCenter; text: "music_off"; iconSize: root.u(46); color: root.m3.m3outline }
                        Word { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: song.media?.title ?? Translation.tr("Nothing playing"); color: song.media ? root.m3.m3primary : root.m3.m3onSurfaceVariant; font { pixelSize: root.u(20); weight: Font.Medium } }
                        Word { visible: text !== ""; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: song.media?.artist ?? ""; color: root.m3.m3onSurfaceVariant; font.pixelSize: root.u(15) }
                        Item { width: 1; height: root.u(12); visible: song.media !== null }
                        Row {
                            visible: song.media !== null
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: root.u(6)
                            Press { symbol: "skip_previous"; name: Translation.tr("Previous"); enabled: song.media?.canPrevious ?? false; onPressed: root.lock.previousSong() }
                            Press { symbol: song.media?.playing ? "pause" : "play_arrow"; name: song.media?.playing ? Translation.tr("Pause") : Translation.tr("Play"); broad: true; on: song.media?.playing ?? false; onPressed: root.lock.toggleSong() }
                            Press { symbol: "skip_next"; name: Translation.tr("Next"); enabled: song.media?.canNext ?? false; onPressed: root.lock.nextSong() }
                        }
                    }
                }
            }

            // ---- middle
            Item {
                id: middle
                anchors.horizontalCenter: parent.horizontalCenter
                width: root.u(450)
                height: parent.height

                Row {
                    id: time
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: root.wide ? root.u(2) : root.u(24)
                    spacing: root.u(16)
                    component Digits: Text {
                        height: root.u(150)
                        verticalAlignment: Text.AlignVCenter
                        font { family: Appearance.font.family.numbers; pixelSize: root.u(178); weight: Font.DemiBold; variableAxes: ({ wdth: 60, wght: 600 }) }
                        renderType: Text.CurveRendering
                    }
                    Digits { id: hours; text: root.lock.figures.split(":")[0]; color: root.m3.m3primary }
                    Digits { text: root.lock.figures.split(":")[1]; color: root.m3.m3secondary }
                    Rectangle {
                        visible: root.lock.half !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        width: noon.implicitWidth + root.u(22); height: root.u(40); radius: root.u(14)
                        color: root.m3.m3surfaceContainerHigh
                        Word { id: noon; anchors.centerIn: parent; text: root.lock.half; font { pixelSize: root.u(18); weight: Font.DemiBold } }
                    }
                }
                Word {
                    id: date
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: time.bottom
                    anchors.topMargin: root.u(8)
                    text: DateTime.calendarLocale.toString(root.lock.now, "dddd • d MMM").toUpperCase()
                    font { pixelSize: root.u(18); weight: Font.DemiBold; letterSpacing: 0.6 }
                }
                Rectangle { // who is connected from outside
                    id: outside
                    visible: root.lock.remote !== ""
                    anchors { horizontalCenter: parent.horizontalCenter; top: date.bottom; topMargin: root.u(10) }
                    width: Math.min(parent.width, outsideRow.implicitWidth + root.u(28)); height: root.u(32); radius: height / 2
                    color: root.m3.m3tertiaryContainer
                    Row {
                        id: outsideRow
                        anchors.centerIn: parent
                        spacing: root.u(8)
                        MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "connected_tv"; iconSize: root.u(18); color: root.m3.m3onTertiaryContainer }
                        Word { anchors.verticalCenter: parent.verticalCenter; text: root.lock.remote; font.pixelSize: root.u(14); color: root.m3.m3onTertiaryContainer }
                    }
                }

                Item {
                    id: face
                    visible: root.wide
                    anchors { horizontalCenter: parent.horizontalCenter; top: date.bottom; bottom: pill.top; topMargin: root.u(48); bottomMargin: root.u(24) }
                    width: height
                    MaterialShape { id: outline; anchors.fill: parent; shape: root.lock.wrong ? MaterialShape.Shape.SoftBurst : root.lock.leaving ? MaterialShape.Shape.Circle : MaterialShape.Shape.ClamShell; color: root.m3.m3surfaceContainerHighest; layer.enabled: true }
                    Shapes.Masked {
                        anchors.fill: parent
                        mask: outline
                        visible: Shapes.Account.picture !== ""
                        Image { anchors.fill: parent; source: Shapes.Account.picture; autoTransform: true; sourceSize: Qt.size(face.width * 1.5, face.height * 1.5); fillMode: Image.PreserveAspectCrop; asynchronous: true }
                    }
                    Word { visible: Shapes.Account.picture === ""; anchors.centerIn: parent; text: Shapes.Account.initial; font { pixelSize: Math.round(face.height * 0.42); weight: Font.DemiBold } color: root.m3.m3onSurfaceVariant }
                }

                Rectangle {
                    id: pill
                    readonly property bool typing: root.lock.length > 0
                    visible: root.wide
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: words.top; bottomMargin: root.u(14) }
                    height: root.u(54)
                    width: typing ? root.u(380) : Math.min(root.u(380), hint.implicitWidth + 2 * height + root.u(28))
                    radius: height / 2
                    color: root.m3.m3surfaceContainer
                    border { width: root.lock.wrong ? 2 : 0; color: root.m3.m3error }
                    transform: Translate { id: aside }
                    Shake { id: no; target: aside }
                    Connections { target: root.lock; function onRefused() { no.play(); } function onFingerRefused() { finger.item?.fail(); } }
                    Behavior on width { Anim { type: Anim.DefaultSpatial } }

                    Item {
                        id: sign
                        width: parent.height
                        height: width
                        Loader {
                            id: finger
                            anchors.centerIn: parent
                            active: root.lock.finger !== "" && !root.lock.busy
                            sourceComponent: FingerprintIndicator { size: root.u(38); iconSize: root.u(24); animate: !root.lock.still; fpState: root.lock.finger === "failed" ? "scanning" : root.lock.finger }
                        }
                        MaterialLoadingIndicator { anchors.centerIn: parent; visible: root.lock.busy; loading: visible; implicitSize: root.u(38) }
                        MaterialSymbol { anchors.centerIn: parent; visible: root.lock.finger === "" && !root.lock.busy; text: "lock"; fill: 1; iconSize: root.u(22); color: root.m3.m3onSurfaceVariant }
                    }
                    Word {
                        id: hint
                        anchors { left: sign.right; right: enter.left; verticalCenter: parent.verticalCenter }
                        horizontalAlignment: Text.AlignHCenter
                        text: root.lock.busy ? Translation.tr("Checking…") : ({ shutdown: Translation.tr("Password to shut down"), restart: Translation.tr("Password to restart"), firmware: Translation.tr("Password to restart to firmware") })[root.lock.action] ?? Translation.tr("Enter password")
                        color: root.lock.busy ? root.m3.m3secondary : root.m3.m3onSurfaceVariant
                        font.pixelSize: root.u(16)
                        opacity: pill.typing && !root.lock.busy ? 0 : 1
                        Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                    }
                    LockDots {
                        anchors { left: sign.right; right: enter.left; top: parent.top; bottom: parent.bottom; margins: root.u(4) }
                        length: root.lock.busy ? 0 : root.lock.length
                        spacing: root.u(5)
                        dot: Item { // a shape that settles into a dot
                            id: mark
                            readonly property var kinds: [MaterialShape.Shape.Slanted, MaterialShape.Shape.Arch, MaterialShape.Shape.SoftBurst, MaterialShape.Shape.Triangle, MaterialShape.Shape.Diamond, MaterialShape.Shape.ClamShell, MaterialShape.Shape.Pentagon, MaterialShape.Shape.Gem, MaterialShape.Shape.Sunny, MaterialShape.Shape.Cookie4Sided, MaterialShape.Shape.Ghostish]
                            implicitWidth: root.u(16); implicitHeight: root.u(24)
                            MaterialShape { id: figure; anchors.centerIn: parent; implicitSize: root.u(22); shape: mark.kinds[((mark.parent?.place ?? 0) * 7 + 2) % mark.kinds.length]; color: root.m3.m3onSurface }
                            SequentialAnimation {
                                running: true
                                ParallelAnimation {
                                    Anim { target: figure; property: "opacity"; from: 0; to: 1; type: Anim.DefaultEffects }
                                    Anim { target: figure; property: "scale"; from: 0; to: 1; type: Anim.FastSpatial }
                                }
                                PauseAnimation { duration: 180 }
                                ScriptAction { script: figure.shape = MaterialShape.Shape.Circle }
                                Anim { target: figure; property: "scale"; to: 0.62; type: Anim.FastSpatial }
                            }
                        }
                    }
                    Item {
                        id: enter
                        anchors.right: parent.right
                        width: parent.height
                        height: width
                        MaterialShape {
                            anchors.centerIn: parent
                            implicitSize: root.u(42)
                            shape: pill.typing ? MaterialShape.Shape.Arrow : MaterialShape.Shape.Circle
                            color: pill.typing ? root.m3.m3primary : root.m3.m3surfaceContainerHigh
                            rotation: 90
                            scale: !pill.typing ? 1 : enterArea.pressed ? 0.6 : enterArea.containsMouse ? 0.85 : 0.75
                            Behavior on scale { Anim { type: Anim.FastSpatial } }
                        }
                        MaterialSymbol { anchors.centerIn: parent; text: root.lock.leaving ? "check" : "arrow_forward"; iconSize: root.u(22); color: root.m3.m3onSurfaceVariant; opacity: pill.typing ? 0 : 1 }
                        MouseArea { id: enterArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.lock.submit() }
                        Accessible.role: Accessible.Button
                        Accessible.name: Translation.tr("Unlock")
                        Accessible.onPressAction: root.lock.submit()
                    }
                }

                Word { // what just happened
                    id: words
                    visible: root.wide
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: tools.top; bottomMargin: root.u(18) }
                    width: parent.width
                    height: root.u(22)
                    horizontalAlignment: Text.AlignHCenter
                    property string said: ""
                    readonly property string news: root.lock.action !== "" && !root.lock.alarm && !root.lock.capsLock ? "" : root.lock.message
                    onNewsChanged: if (news !== "") said = news
                    text: said
                    color: root.lock.alarm || root.lock.capsLock ? root.m3.m3error : root.m3.m3onSurfaceVariant
                    font { pixelSize: root.u(15); weight: Font.Medium }
                    scale: news !== "" ? 1 : 0.7
                    opacity: news !== "" ? 1 : 0
                    Behavior on scale { Anim { type: Anim.DefaultSpatial } }
                    Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                }
                Row {
                    id: tools
                    visible: root.wide
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                    spacing: root.u(8)
                    Press { id: powerKey; symbol: "power_settings_new"; name: Translation.tr("Power"); on: root.lock.powerOpen || root.lock.action !== ""; ring: root.lock.powerFocus; onPressed: root.lock.openPower() }
                }
            }

            // ---- right
            Column {
                visible: root.wide
                anchors.right: parent.right
                width: left.width
                height: parent.height
                spacing: root.u(12)

                Sheet {
                    id: gauges
                    width: parent.width
                    height: root.u(156)
                    radius: root.u(28)
                    topRightRadius: root.u(32)
                    ServiceRef { service: ResourceUsage; active: root.visible && !root.lock.still }
                    Row {
                        anchors.centerIn: parent
                        spacing: root.u(12)
                        Gauge { shape: MaterialShape.Shape.Pentagon; symbol: "memory"; value: ResourceUsage.cpuReady ? ResourceUsage.cpuUsage : 0; text: ResourceUsage.cpuText; ground: root.m3.m3primaryContainer; ink: root.m3.m3primary }
                        Gauge { shape: MaterialShape.Shape.Slanted; symbol: "memory_alt"; value: ResourceUsage.ready ? ResourceUsage.memoryUsedPercentage : 0; text: ResourceUsage.memoryText; ground: root.m3.m3tertiaryContainer; ink: root.m3.m3tertiary }
                        Gauge {
                            readonly property var charge: root.lock.battery
                            visible: charge !== null
                            shape: MaterialShape.Shape.Gem
                            symbol: charge?.charging ? "bolt" : charge?.plugged ? "power" : Icons.getBatteryIcon(charge?.percent ?? 0)
                            value: (charge?.percent ?? 0) / 100
                            text: `${charge?.percent ?? 0}%`
                            ground: charge?.low ? root.m3.m3errorContainer : root.m3.m3secondaryContainer
                            ink: charge?.low ? root.m3.m3error : root.m3.m3secondary
                        }
                    }
                }

                Sheet {
                    width: parent.width
                    height: parent.height - y
                    bottomRightRadius: root.u(32)
                    Word {
                        x: root.u(22); y: root.u(18)
                        text: root.lock.notifications > 0 ? (root.lock.notifications === 1 ? Translation.tr("1 notification") : Translation.tr("%1 notifications").arg(root.lock.notifications)) : Translation.tr("Notifications")
                        color: root.m3.m3outline
                        font { pixelSize: root.u(15); weight: Font.Medium }
                    }
                    Column {
                        anchors.centerIn: parent
                        visible: root.lock.notices.length === 0
                        spacing: root.u(10)
                        MaterialShapeWrappedMaterialSymbol {
                            anchors.horizontalCenter: parent.horizontalCenter
                            shape: MaterialShape.Shape.Clover4Leaf
                            text: root.lock.notifications > 0 ? "notifications_unread" : root.lock.notifications < 0 ? "visibility_off" : "notifications"
                            iconSize: root.u(52)
                            padding: root.u(30)
                            color: root.lock.notifications > 0 ? root.m3.m3primaryContainer : root.m3.m3surfaceContainerHigh
                            colSymbol: root.lock.notifications > 0 ? root.m3.m3onPrimaryContainer : root.m3.m3outline
                        }
                        Word {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.lock.notifications > 0 ? Translation.tr("Unlock to read them") : root.lock.notifications < 0 ? Translation.tr("Hidden while locked") : Translation.tr("All caught up")
                            color: root.m3.m3onSurfaceVariant
                            font.pixelSize: root.u(16)
                        }
                    }
                    Column {
                        x: root.u(14); y: root.u(54)
                        width: parent.width - 2 * x
                        spacing: root.u(8)
                        Repeater {
                            model: root.lock.notices
                            Rectangle {
                                id: notice
                                required property var modelData
                                width: parent.width
                                height: root.u(66)
                                radius: root.u(16)
                                color: root.m3.m3surfaceContainerHigh
                                Word { x: root.u(16); y: root.u(10); width: parent.width - 2 * x; text: notice.modelData.app; color: root.m3.m3primary; font { pixelSize: root.u(14); weight: Font.Medium } }
                                Word { x: root.u(16); y: root.u(33); width: parent.width - 2 * x; text: notice.modelData.text; font.pixelSize: root.u(15) }
                            }
                        }
                    }
                }
            }
        }
    }

    component Press: Rectangle {
        id: press
        property string symbol: ""
        property string name: ""
        property bool on: false
        property bool broad: false
        property bool ring: false
        signal pressed()
        height: root.u(42)
        width: broad ? root.u(78) : height
        radius: area.pressed ? root.u(12) : on ? root.u(15) : height / 2
        color: on ? root.m3.m3primary : area.containsMouse ? root.m3.m3surfaceContainerHighest : root.m3.m3secondaryContainer
        opacity: enabled ? 1 : 0.4
        Behavior on radius { Anim { type: Anim.FastSpatial } }
        Behavior on color { CAnim {} }
        MaterialSymbol { anchors.centerIn: parent; text: press.symbol; iconSize: root.u(22); fill: 1; color: press.on ? root.m3.m3onPrimary : root.m3.m3onSecondaryContainer }
        Rectangle { visible: press.ring; anchors { fill: parent; margins: -4 } radius: height / 2; color: "transparent"; border { width: 2; color: root.m3.m3primary } }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: press.pressed() }
        Accessible.role: Accessible.Button
        Accessible.name: press.name
        Accessible.onPressAction: press.pressed()
    }

    component Gauge: Item {
        id: gauge
        property int shape
        property string symbol: ""
        property string text: ""
        property real value: 0
        property color ground
        property color ink
        width: root.u(114)
        height: width
        property real shown: Math.max(0, Math.min(1, value))
        Behavior on shown { Anim { type: Anim.StandardLarge } }
        MaterialShape { id: body; anchors.fill: parent; shape: gauge.shape; color: gauge.ground; layer.enabled: true }
        Shapes.Masked {
            anchors.fill: parent
            mask: body
            Shape {
                y: parent.height * (1 - gauge.shown) - root.u(4)
                width: parent.width
                height: parent.height + root.u(8)
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeWidth: -1
                    fillColor: Qt.alpha(gauge.ink, 0.32)
                    PathPolyline {
                        path: {
                            const out = [Qt.point(0, gauge.height * 1.1)];
                            for (let i = 0; i <= 36; i++) out.push(Qt.point(i / 36 * gauge.width, root.u(4) * (1 + Math.sin(i / 36 * Math.PI * 4))));
                            out.push(Qt.point(gauge.width, gauge.height * 1.1));
                            return out;
                        }
                    }
                }
            }
        }
        Column {
            anchors.centerIn: parent
            MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: gauge.symbol; iconSize: root.u(22); fill: 1; color: gauge.ink }
            Word { anchors.horizontalCenter: parent.horizontalCenter; text: gauge.text; color: gauge.ink; font { pixelSize: root.u(27); weight: Font.DemiBold; variableAxes: ({ wdth: 70, wght: 600 }) } }
        }
    }
}
