// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (modules/shared/lock/LockSurface.qml: the clock first, the login on a touch; families/iris: the island and the glass cards).
pragma ComponentBehavior: Bound
import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.widgets.shake
import qs.modules.ii.lock
import "../shapes/faces" as Shapes
import "widgets"
import "."

// A light clock over the wallpaper, the island above it with what the lock has to say, and glass cards along the bottom.
// A touch moves the clock up and brings the picture, the name and the field.
Item {
    id: root
    required property LockState lock
    readonly property Item field: ask
    readonly property Item clock: figures
    readonly property Item power: powerKey

    Look { id: look }
    readonly property real k: Math.min(1.5, Math.max(0.68, Math.min(width / 1920, height / 1080)))
    function u(v: real): int { return Math.round(v * root.k); }
    readonly property bool login: root.lock.here && !root.lock.resting
    property real open: root.login ? 1 : 0
    Behavior on open { Anim { type: Anim.SlowSpatial } }
    readonly property bool bad: root.lock.alarm || root.lock.wrong

    component Say: Label { look: look; property real px: 14; size: px * root.k / look.k }

    Rectangle { anchors.fill: parent; color: Qt.alpha(look.dark ? "#000000" : "#ffffff", (look.dark ? 0.26 : 0.34) + 0.16 * root.open); opacity: Math.min(1, root.lock.enter * 1.5) * (1 - root.lock.leave) }

    // ---- the island
    Rectangle {
        id: island
        readonly property string news: root.lock.leaving ? Translation.tr("Welcome back") : root.lock.busy ? Translation.tr("Checking…") : root.lock.message !== "" ? root.lock.message : root.lock.remote !== "" ? root.lock.remote : ""
        readonly property string says: news !== "" ? news : root.lock.here && root.lock.length === 0 && ["scanning", "idle"].includes(root.lock.finger) ? Translation.tr("Touch the sensor or type your password") : Translation.tr("Locked")
        readonly property color tone: root.lock.leaving ? look.accent : root.bad || root.lock.capsLock && root.lock.message !== "" ? look.danger : look.ink
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.u(14) - (height + root.u(24)) * (1 - root.lock.rise(0)) - root.u(20) * root.lock.fall(0)
        opacity: 1 - root.lock.fall(0)
        width: words.implicitWidth + root.u(86)
        height: root.u(news !== "" ? 54 : 44)
        radius: height / 2
        color: look.surface
        border { width: 1; color: Qt.alpha(tone, 0.14) }
        clip: true
        Behavior on width { Anim { type: Anim.SlowSpatial } }
        Behavior on height { Anim { type: Anim.SlowSpatial } }
        Symbol { id: mark; look: look; x: root.u(20); anchors.verticalCenter: parent.verticalCenter; text: root.lock.leaving ? "lock_open" : root.lock.message !== "" && root.lock.capsLock && !root.bad ? "keyboard_capslock" : root.bad ? "error" : root.lock.remote !== "" ? "connected_tv" : "lock"; fill: 1; size: 20 * root.k / look.k; color: island.tone }
        Say { id: words; anchors { left: mark.right; leftMargin: root.u(12); verticalCenter: parent.verticalCenter } text: island.says; px: island.news !== "" ? 16 : 14; color: island.tone }
    }

    // ---- the time
    Column {
        id: time
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * (0.3 - 0.16 * root.open)) + root.u(24) * (1 - root.lock.rise(1)) - root.u(20) * root.lock.fall(1)
        scale: 1 - 0.3 * root.open
        opacity: root.lock.rise(1) * (1 - root.lock.fall(1))
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: root.u(12)
            Say { id: figures; text: root.lock.figures; px: 168; font { family: look.numbers; weight: Font.Light; letterSpacing: -3 } renderType: Text.CurveRendering }
            Say { visible: text !== ""; anchors.baseline: figures.baseline; text: root.lock.half; px: 28; color: look.second }
        }
        Say { anchors.horizontalCenter: parent.horizontalCenter; text: look.cap(Qt.locale().toString(root.lock.now, "dddd, d MMMM")); px: 26 }
    }

    // ---- the login
    Column {
        id: sheet
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * 0.42) + root.u(40) * (1 - root.open)
        width: root.u(360)
        spacing: root.u(16)
        opacity: Math.max(0, Math.min(1, root.open * 1.6 - 0.6)) * (1 - root.lock.fall(2))
        visible: root.lock.here && opacity > 0
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: root.u(104); height: width
            Rectangle { anchors { fill: parent; margins: -root.u(6) } radius: width / 2; color: "transparent"; border { width: 2; color: root.bad ? look.danger : look.accent } opacity: root.bad || root.lock.length > 0 || root.lock.busy ? 1 : 0.35; Behavior on opacity { Anim { type: Anim.DefaultEffects } } }
            Shapes.Avatar { anchors.fill: parent }
        }
        Say { anchors.horizontalCenter: parent.horizontalCenter; text: root.lock.user; px: 21; font.weight: Font.DemiBold }
        Rectangle {
            id: ask
            width: parent.width
            height: root.u(54)
            radius: height / 2
            color: Qt.alpha(look.surface, look.dark ? 0.72 : 0.82)
            border { width: 1; color: root.bad ? look.danger : root.lock.length > 0 ? look.accent : look.hairline }
            transform: Translate { id: aside }
            Shake { id: no; target: aside }
            Connections { target: root.lock; function onRefused() { no.play(); } function onFingerRefused() { finger.item?.fail(); } }
            Item {
                id: sign
                width: parent.height; height: width
                Loader {
                    id: finger
                    anchors.centerIn: parent
                    active: root.lock.finger !== "" && !root.lock.busy
                    sourceComponent: FingerprintIndicator { size: root.u(38); iconSize: root.u(24); animate: !root.lock.still; fpState: root.lock.finger === "failed" ? "scanning" : root.lock.finger }
                }
                Symbol { anchors.centerIn: parent; look: look; visible: root.lock.finger === "" && !root.lock.busy; text: "lock"; fill: 1; size: 20 * root.k / look.k; color: look.second }
                MaterialLoadingIndicator { anchors.centerIn: parent; visible: root.lock.busy; loading: visible; implicitSize: root.u(38) }
            }
            Say {
                anchors { left: sign.right; right: go.left; verticalCenter: parent.verticalCenter }
                horizontalAlignment: Text.AlignHCenter
                visible: root.lock.length === 0 || root.lock.busy
                text: root.lock.busy ? Translation.tr("Checking…") : root.lock.prompt
                px: 15
                color: root.bad ? look.danger : look.second
            }
            LockDots {
                anchors { left: sign.right; right: go.left; top: parent.top; bottom: parent.bottom }
                length: root.lock.busy ? 0 : root.lock.length
                spacing: root.u(8)
                dot: Rectangle {
                    id: mark2
                    width: root.u(10); height: width; radius: width / 2; color: look.ink
                    Anim { running: true; target: mark2; property: "scale"; from: 0; to: 1; type: Anim.FastSpatial }
                }
            }
            Press { id: go; look: look; anchors { right: parent.right; rightMargin: root.u(7); verticalCenter: parent.verticalCenter } implicitWidth: root.u(40); implicitHeight: width; symbol: "arrow_forward"; symbolSize: 20 * root.k / look.k; name: Translation.tr("Unlock"); on: root.lock.length > 0; onActivated: root.lock.submit() }
        }
    }

    // ---- the cards
    component Part: Face {
        property int turn: 2
        height: root.u(116)
        padding: root.u(16)
        opacity: root.lock.rise(turn) * (1 - root.lock.fall(turn))
        transform: Translate { y: root.u(26) * (1 - root.lock.rise(turn)) + root.u(16) * root.lock.fall(turn) }
    }
    Row {
        id: cards
        visible: root.lock.here
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: root.u(84) }
        spacing: root.u(16)
        Part {
            visible: root.lock.weather !== null
            width: root.u(250)
            Symbol { id: cloud; look: look; anchors.verticalCenter: parent.verticalCenter; text: root.lock.weather?.icon ?? ""; fill: 1; size: 46 * root.k / look.k; color: look.accent }
            Column {
                anchors { left: cloud.right; leftMargin: root.u(16); right: parent.right; verticalCenter: parent.verticalCenter }
                Say { text: root.lock.weather?.temp ?? ""; px: 28; font.weight: Font.DemiBold }
                Say { width: parent.width; text: root.lock.weather?.text ?? ""; color: look.second }
            }
        }
        Part {
            id: song
            turn: 3
            readonly property var media: root.lock.media
            visible: media !== null
            width: root.u(400)
            Cover { id: cover; look: look; width: root.u(84); height: width; radius: root.u(14) }
            Column {
                anchors { left: cover.right; leftMargin: root.u(16); right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: root.u(2)
                Say { width: parent.width; text: song.media?.title ?? ""; px: 16; font.weight: Font.DemiBold }
                Say { width: parent.width; text: song.media?.artist ?? ""; px: 13; color: look.second }
                Row {
                    topPadding: root.u(5)
                    spacing: root.u(6)
                    component Mini: Press { look: look; implicitWidth: root.u(34); implicitHeight: width; symbolSize: 20 * root.k / look.k }
                    Mini { symbol: "skip_previous"; bare: true; name: Translation.tr("Previous"); enabled: song.media?.canPrevious ?? false; onActivated: root.lock.previousSong() }
                    Mini { symbol: song.media?.playing ? "pause" : "play_arrow"; on: true; name: song.media?.playing ? Translation.tr("Pause") : Translation.tr("Play"); onActivated: root.lock.toggleSong() }
                    Mini { symbol: "skip_next"; bare: true; name: Translation.tr("Next"); enabled: song.media?.canNext ?? false; onActivated: root.lock.nextSong() }
                }
            }
        }
        Part {
            turn: 4
            visible: root.lock.notifications >= 0
            width: root.u(root.lock.notices.length > 0 ? 320 : 250)
            Symbol { id: bell; look: look; anchors.verticalCenter: parent.verticalCenter; visible: root.lock.notices.length === 0; text: root.lock.notifications > 0 ? "notifications_unread" : "notifications"; fill: 1; size: 40 * root.k / look.k; color: root.lock.notifications > 0 ? look.accent : look.third }
            Column {
                visible: bell.visible
                anchors { left: bell.right; leftMargin: root.u(16); right: parent.right; verticalCenter: parent.verticalCenter }
                Say { visible: root.lock.notifications > 0; text: root.lock.notifications; px: 28; font.weight: Font.DemiBold }
                Say { width: parent.width; text: root.lock.notifications === 0 ? Translation.tr("All caught up") : Translation.tr("Notifications"); color: look.second }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                spacing: root.u(5)
                Repeater {
                    model: root.lock.notices.slice(0, 2)
                    Column {
                        id: notice
                        required property var modelData
                        width: parent.width
                        Say { width: parent.width; text: notice.modelData.app; px: 12; color: look.accent }
                        Say { width: parent.width; text: notice.modelData.text; px: 14 }
                    }
                }
            }
        }
    }

    // ---- the corners
    Row {
        visible: root.lock.here
        anchors { left: parent.left; bottom: parent.bottom; margins: root.u(28) }
        opacity: root.lock.rise(4) * (1 - root.lock.fall(4))
        spacing: root.u(20)
        Row {
            visible: root.lock.battery !== null
            spacing: root.u(6)
            readonly property color tone: root.lock.battery?.low ? look.danger : look.ink
            Symbol { anchors.verticalCenter: parent.verticalCenter; look: look; text: root.lock.battery?.charging ? "bolt" : root.lock.battery?.plugged ? "power" : Icons.getBatteryIcon(root.lock.battery?.percent ?? 0); fill: 1; size: 20 * root.k / look.k; color: parent.tone }
            Say { anchors.verticalCenter: parent.verticalCenter; text: `${root.lock.battery?.percent ?? 0}%`; px: 15; color: parent.tone }
        }
        Row {
            visible: root.lock.layout !== ""
            spacing: root.u(6)
            Symbol { anchors.verticalCenter: parent.verticalCenter; look: look; text: "keyboard"; fill: 1; size: 20 * root.k / look.k }
            Say { anchors.verticalCenter: parent.verticalCenter; text: root.lock.layout; px: 15 }
        }
    }
    Press {
        id: powerKey
        look: look
        visible: root.lock.here
        anchors { right: parent.right; bottom: parent.bottom; margins: root.u(20) }
        opacity: root.lock.rise(4) * (1 - root.lock.fall(4))
        implicitWidth: root.u(44); implicitHeight: width
        symbol: "power_settings_new"
        symbolSize: 22 * root.k / look.k
        name: Translation.tr("Power")
        on: root.lock.powerOpen || root.lock.powerFocus || root.lock.action !== ""
        onActivated: root.lock.openPower()
    }
}
