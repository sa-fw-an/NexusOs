// The text blocks and the clock are from caelestia-desktop-hud, modules/background (GPL-3.0).
pragma ComponentBehavior: Bound
import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.widgets.shake
import qs.modules.ii.lock
import "../fluid/media"
import "."

// Everything written straight on the wallpaper: the time across the middle, the password on a thin line under it, and a
// block of text in each corner.
Item {
    id: root
    required property LockState lock
    readonly property bool followsSong: true
    readonly property Item field: ask
    readonly property Item clock: time
    readonly property Item power: powerKey

    readonly property var m3: Appearance.m3colors
    readonly property real k: Math.min(1.5, Math.max(0.68, Math.min(width / 1920, height / 1080)))
    function u(v: real): int { return Math.round(v * root.k); }
    readonly property color news: root.lock.alarm || root.lock.wrong || root.lock.capsLock ? root.m3.m3error : root.m3.m3primary

    component Part: Block {
        textScale: 1
        property int turn: 0
        unit: root.k
        opacity: root.lock.rise(turn) * (1 - root.lock.fall(turn))
        transform: Translate { y: root.u(18) * (1 - root.lock.rise(turn)) - root.u(14) * root.lock.fall(turn) }
    }
    component Key: MaterialSymbol {
        id: key
        property string name: ""
        signal pressed()
        iconSize: root.u(26)
        fill: 1
        color: root.m3.m3onSurface
        opacity: !enabled ? 0.35 : area.containsMouse ? 1 : 0.85
        scale: area.pressed ? 0.86 : area.containsMouse ? 1.12 : 1
        Behavior on scale { Anim { type: Anim.FastSpatial } }
        MouseArea { id: area; anchors { fill: parent; margins: -root.u(8) } hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: key.pressed() }
        Accessible.role: Accessible.Button
        Accessible.name: key.name
        Accessible.onPressAction: key.pressed()
    }

    Image { // sharp: the words have their own soft ground
        id: wall
        autoTransform: true // a photo held upright, as on the desktop
        readonly property string file: /\.(mp4|webm|mkv|avi|mov)$/i.test(Config.options.background.wallpaperPath) ? Config.options.background.thumbnailPath : Config.options.background.wallpaperPath
        anchors.fill: parent
        source: FileUtils.fileUrl(file)
        sourceSize: Qt.size(root.width, root.height)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        property real there: status === Image.Ready ? 1 : 0
        Behavior on there { Anim { type: Anim.SlowEffects } }
        opacity: there * Math.min(1, root.lock.enter * 1.6) * (1 - root.lock.leave)
        Rectangle { anchors.fill: parent; color: Qt.alpha(root.m3.m3background, root.m3.darkmode ? 0.34 : 0.58) }
    }

    ClockFace {
        id: time
        width: root.u(1040)
        height: root.u(400)
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.lock.here ? Math.round(parent.height * 0.22) : Math.round((parent.height - height) / 2)
        opacity: root.lock.rise(0) * (1 - root.lock.fall(0))
        scale: 1 + 0.05 * (1 - root.lock.rise(0)) + 0.04 * root.lock.fall(0)
    }
    Part {
        turn: 1
        visible: root.lock.remote !== ""
        anchors { horizontalCenter: parent.horizontalCenter; bottom: time.top; bottomMargin: root.u(22) }
        width: outside.width
        height: outside.height
        Row {
            id: outside
            spacing: root.u(9)
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "connected_tv"; iconSize: root.u(20); color: root.m3.m3tertiary }
            Words { anchors.verticalCenter: parent.verticalCenter; text: root.lock.remote; color: root.m3.m3tertiary; font { pixelSize: root.u(16); weight: Font.Bold } }
        }
    }

    Part {
        id: ask
        turn: 1
        visible: root.lock.here
        anchors.horizontalCenter: parent.horizontalCenter
        y: time.y + time.height + root.u(56)
        width: root.u(400)
        height: root.u(116)
        Item {
            id: line
            anchors.fill: parent
            transform: Translate { id: aside }
            Shake { id: no; target: aside }
            Connections { target: root.lock; function onRefused() { no.play(); } function onFingerRefused() { finger.item?.fail(); } }
            Words {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.lock.user
                font { pixelSize: root.u(20); weight: Font.Bold }
            }
            Item {
                id: row
                y: root.u(36)
                width: parent.width
                height: root.u(44)
                Item {
                    id: sign
                    width: root.u(36)
                    height: parent.height
                    Loader {
                        id: finger
                        anchors.centerIn: parent
                        active: root.lock.finger !== "" && !root.lock.busy
                        sourceComponent: FingerprintIndicator { size: root.u(34); iconSize: root.u(24); animate: !root.lock.still; fpState: root.lock.finger === "failed" ? "scanning" : root.lock.finger }
                    }
                    MaterialSymbol { anchors.centerIn: parent; visible: root.lock.finger === "" && !root.lock.busy; text: "lock"; fill: 1; iconSize: root.u(22); color: root.m3.m3primary }
                    MaterialLoadingIndicator { anchors.centerIn: parent; visible: root.lock.busy; loading: visible; implicitSize: root.u(34) }
                }
                Words {
                    anchors { left: sign.right; right: go.left; verticalCenter: parent.verticalCenter }
                    horizontalAlignment: Text.AlignHCenter
                    text: root.lock.busy ? Translation.tr("Checking…") : root.lock.prompt
                    visible: root.lock.length === 0 || root.lock.busy
                    color: root.lock.alarm ? root.m3.m3error : root.m3.m3onSurface
                    font { pixelSize: root.u(17); weight: root.lock.alarm ? Font.Bold : Font.Medium }
                }
                LockDots {
                    anchors { left: sign.right; right: go.left; top: parent.top; bottom: parent.bottom }
                    length: root.lock.busy ? 0 : root.lock.length
                    spacing: root.u(9)
                    dot: Rectangle {
                        width: root.u(11); height: width; radius: width / 2
                        color: root.m3.m3primary
                        Component.onCompleted: pop.start()
                        Anim { id: pop; target: parent; property: "scale"; from: 0; to: 1; type: Anim.FastSpatial }
                    }
                }
                Key { id: go; anchors { right: parent.right; rightMargin: root.u(4); verticalCenter: parent.verticalCenter } text: "arrow_forward"; name: Translation.tr("Unlock"); enabled: root.lock.length > 0; color: enabled ? root.m3.m3primary : root.m3.m3onSurface; onPressed: root.lock.submit() }
            }
            Rectangle { y: row.y + row.height + root.u(2); width: parent.width; height: Math.max(1, root.u(2)); radius: 1; color: Qt.alpha(root.m3.m3onSurface, 0.28) }
            Rectangle { // fills from the middle while typing, and turns red
                y: row.y + row.height + root.u(2)
                anchors.horizontalCenter: parent.horizontalCenter
                width: root.lock.length > 0 || root.lock.busy || root.lock.alarm ? parent.width : root.u(56)
                height: Math.max(1, root.u(2)); radius: 1
                color: root.news
                Behavior on width { Anim { type: Anim.DefaultSpatial } }
                Behavior on color { CAnim {} }
            }
            Words {
                anchors.horizontalCenter: parent.horizontalCenter
                y: row.y + row.height + root.u(11)
                visible: root.lock.length > 0
                text: root.lock.message
                color: root.news
                font { pixelSize: root.u(14); weight: Font.Medium }
            }
        }
    }

    readonly property int side: u(72)
    Part {
        turn: 2
        visible: root.lock.here && root.lock.weather !== null
        x: root.side; y: root.side
        width: root.u(330); height: root.u(118)
        heading: Translation.tr("Weather")
        Row {
            spacing: root.u(16)
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: root.lock.weather?.icon ?? ""; iconSize: root.u(58); color: root.m3.m3primary }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                Words { text: root.lock.weather?.temp ?? ""; font { pixelSize: root.u(36); weight: Font.Black } }
                Words { text: root.lock.weather?.text ?? ""; font.pixelSize: root.u(16); width: Math.min(implicitWidth, root.u(240)) }
            }
        }
    }
    Part {
        turn: 2
        visible: root.lock.here && root.lock.notifications >= 0
        x: root.width - width - root.side; y: root.side
        width: root.u(330); height: root.u(root.lock.notices.length > 0 ? 35 + root.lock.notices.length * 54 : 90)
        heading: Translation.tr("Notifications")
        Row {
            visible: root.lock.notices.length === 0
            spacing: root.u(14)
            Words { visible: root.lock.notifications > 0; text: root.lock.notifications; color: root.m3.m3primary; font { pixelSize: root.u(42); weight: Font.Black } }
            Words { anchors.verticalCenter: parent.verticalCenter; text: root.lock.notifications > 0 ? Translation.tr("Unlock to read them") : Translation.tr("All caught up"); font.pixelSize: root.u(16) }
        }
        Column {
            spacing: root.u(10)
            Repeater {
                model: root.lock.notices
                Column {
                    id: notice
                    required property var modelData
                    Words { width: root.u(330); text: notice.modelData.app; color: root.m3.m3primary; font { pixelSize: root.u(14); weight: Font.Bold } }
                    Words { width: root.u(330); text: notice.modelData.text; font.pixelSize: root.u(16) }
                }
            }
        }
    }
    Part {
        id: song
        turn: 3
        readonly property var media: root.lock.media
        visible: root.lock.here && media !== null
        x: root.side; y: root.height - height - root.side
        width: root.u(400); height: root.u(145)
        heading: Translation.tr("Now playing")
        Cover { id: cover; width: root.u(96); height: width; radius: root.u(14) }
        Column {
            x: cover.width + root.u(18)
            width: parent.width - x
            spacing: root.u(3)
            Words { width: parent.width; text: song.media?.title ?? ""; font { pixelSize: root.u(19); weight: Font.Bold } }
            Words { width: parent.width; text: song.media?.artist ?? ""; color: root.m3.m3onSurfaceVariant; font.pixelSize: root.u(15) }
            Row {
                topPadding: root.u(8)
                spacing: root.u(22)
                Key { text: "skip_previous"; name: Translation.tr("Previous"); enabled: song.media?.canPrevious ?? false; onPressed: root.lock.previousSong() }
                Key { text: song.media?.playing ? "pause" : "play_arrow"; name: song.media?.playing ? Translation.tr("Pause") : Translation.tr("Play"); color: root.m3.m3primary; onPressed: root.lock.toggleSong() }
                Key { text: "skip_next"; name: Translation.tr("Next"); enabled: song.media?.canNext ?? false; onPressed: root.lock.nextSong() }
            }
        }
        Rectangle {
            y: root.u(107)
            visible: root.lock.songLength > 0
            width: parent.width; height: Math.max(2, root.u(3)); radius: height / 2
            color: Qt.alpha(root.m3.m3onSurface, 0.25)
            Rectangle { width: parent.width * Math.min(1, root.lock.songPosition / Math.max(1, root.lock.songLength)); height: parent.height; radius: height / 2; color: root.m3.m3primary }
        }
    }
    Part {
        turn: 3
        visible: root.lock.here
        x: root.width - width - root.side; y: root.height - height - root.side
        width: root.u(330); height: root.u(76)
        heading: Translation.tr("Locked")
        Row {
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            spacing: root.u(22)
            Row {
                visible: root.lock.battery !== null
                spacing: root.u(7)
                readonly property color tone: root.lock.battery?.low ? root.m3.m3error : root.m3.m3onSurface
                MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: root.lock.battery?.charging ? "bolt" : root.lock.battery?.plugged ? "power" : Icons.getBatteryIcon(root.lock.battery?.percent ?? 0); fill: 1; iconSize: root.u(21); color: parent.tone }
                Words { anchors.verticalCenter: parent.verticalCenter; text: `${root.lock.battery?.percent ?? 0}%`; color: parent.tone; font { pixelSize: root.u(18); weight: Font.Bold } }
            }
            Row {
                visible: root.lock.layout !== ""
                spacing: root.u(7)
                MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "keyboard"; fill: 1; iconSize: root.u(21) }
                Words { anchors.verticalCenter: parent.verticalCenter; text: root.lock.layout; font { pixelSize: root.u(18); weight: Font.Bold } }
            }
        }
        Key { id: powerKey; anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: "power_settings_new"; name: Translation.tr("Power"); color: root.lock.powerOpen || root.lock.powerFocus || root.lock.action !== "" ? root.m3.m3primary : root.m3.m3onSurface; onPressed: root.lock.openPower() }
    }
}
