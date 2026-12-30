// The glass, the glyphs and the keys are from iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/nihil/style); clock first and login on a touch as in its modules/shared/lock/LockSurface.qml.
pragma ComponentBehavior: Bound
import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.widgets.shake
import qs.modules.ii.lock
import "../shapes/faces" as Shapes
import "."

// One sheet of smoked glass. At rest only the time is on it; a touch opens it for the login and the line below.
Item {
    id: root
    required property LockState lock
    readonly property Item field: ask
    readonly property Item clock: time
    readonly property Item power: powerKey

    readonly property real k: Math.min(1.5, Math.max(0.72, Math.min(width / 1920, height / 1080))) / Look.k
    readonly property bool wide: root.lock.here && !root.lock.resting
    property real open: root.wide ? 1 : 0
    Behavior on open { Anim { type: Anim.SlowSpatial } }
    readonly property real words: Math.max(0, Math.min(1, root.open * 2 - 1)) // what appears once there is room
    readonly property color news: root.lock.alarm || root.lock.wrong ? Look.danger : Look.ink

    Rectangle { anchors.fill: parent; color: Qt.alpha(Look.ground, Look.dark ? 0.35 : 0.15); opacity: Math.min(1, root.lock.enter * 1.5) * (1 - root.lock.leave) }

    Item {
        id: sheet
        width: 560 + 420 * root.open
        height: 300 + 170 * root.open
        anchors.centerIn: parent
        scale: root.k * Look.k * (0.94 + 0.06 * root.lock.rise(0) - 0.05 * root.lock.fall(0))
        opacity: root.lock.rise(0) * (1 - root.lock.fall(0))
        Glass { anchors.fill: parent; radius: 34; shade: 0.45 }

        Item {
            id: time
            readonly property real wide: 560
            x: 30 * root.open
            y: 44 + 4 * root.open
            width: wide - 80 * root.open
            height: 212
            Row {
                id: figures
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 10
                Words { id: big; text: root.lock.figures; figures: true; size: 132 / Look.k; font { weight: Font.Light; letterSpacing: -4 } }
                Words { visible: text !== ""; anchors { baseline: big.baseline } text: root.lock.half; size: 24 / Look.k; color: Look.second }
            }
            Words {
                anchors { horizontalCenter: parent.horizontalCenter; top: figures.bottom; topMargin: -4 }
                text: Look.cap(Qt.locale().toString(root.lock.now, "dddd, d MMMM"))
                size: 21 / Look.k
                color: Look.second
            }
        }
        Row {
            anchors { horizontalCenter: time.horizontalCenter; top: time.bottom; topMargin: root.lock.weather === null ? 0 : 2 }
            spacing: 9
            opacity: root.lock.remote === "" ? 0 : 1
            visible: opacity > 0
            Icon { anchors.verticalCenter: parent.verticalCenter; text: "connected_tv"; size: 17; color: Look.second }
            Words { text: root.lock.remote; size: 14 / Look.k; color: Look.second }
        }
        Row {
            id: sky
            visible: root.lock.here && root.lock.weather !== null
            opacity: root.words
            anchors.horizontalCenter: time.horizontalCenter
            y: 302
            spacing: 12
            Icon { anchors.verticalCenter: parent.verticalCenter; text: root.lock.weather?.icon ?? ""; size: 28 }
            Words { anchors.verticalCenter: parent.verticalCenter; text: root.lock.weather?.temp ?? ""; figures: true; size: 21 / Look.k; font.weight: Font.Medium }
            Words { anchors.verticalCenter: parent.verticalCenter; text: root.lock.weather?.text ?? ""; size: 16 / Look.k; color: Look.second }
        }

        Rectangle { x: 530; y: 52; width: 1; height: 290; color: Look.line; opacity: root.words }

        Column {
            id: login
            visible: opacity > 0
            opacity: root.words
            x: 570 + 24 * (1 - root.open)
            y: 70
            width: 370
            spacing: 14
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 104; height: 104
                Rectangle { anchors { fill: parent; margins: -5 } radius: width / 2; color: "transparent"; border { width: 2; color: root.lock.wrong || root.lock.alarm ? Look.danger : root.lock.length > 0 || root.lock.busy ? Look.ink : Look.line } Behavior on border.color { CAnim {} } }
                Rectangle { anchors.fill: parent; radius: width / 2; color: Look.fillHover; visible: Shapes.Account.picture === ""; Words { anchors.centerIn: parent; text: Shapes.Account.initial; size: 42 / Look.k; font.weight: Font.Light } }
                Shapes.Avatar { anchors.fill: parent; visible: Shapes.Account.picture !== "" }
            }
            Words { anchors.horizontalCenter: parent.horizontalCenter; text: root.lock.user; size: 19 / Look.k; font.weight: Font.Medium }
            Rectangle {
                id: ask
                width: parent.width
                height: 52
                radius: 26
                color: Look.fill
                border { width: 1; color: root.lock.alarm || root.lock.wrong ? Look.danger : root.lock.length > 0 ? Look.third : Look.line }
                transform: Translate { id: aside }
                Shake { id: no; target: aside }
                Connections { target: root.lock; function onRefused() { no.play(); } function onFingerRefused() { finger.item?.fail(); } }
                Item {
                    id: sign
                    width: 52; height: 52
                    Loader {
                        id: finger
                        anchors.centerIn: parent
                        active: root.lock.finger !== "" && !root.lock.busy
                        sourceComponent: FingerprintIndicator { size: 36; iconSize: 23; animate: !root.lock.still; fpState: root.lock.finger === "failed" ? "scanning" : root.lock.finger; colIcon: Look.second; colAccent: Look.ink; colOnAccent: Look.overAccent; colError: Look.danger }
                    }
                    Icon { anchors.centerIn: parent; visible: root.lock.finger === "" && !root.lock.busy; text: "lock"; size: 20; color: Look.second }
                    MaterialSymbol {
                        anchors.centerIn: parent
                        visible: root.lock.busy
                        text: "progress_activity"
                        iconSize: 24
                        color: Look.ink
                        RotationAnimation on rotation { running: root.lock.busy && root.visible; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
                    }
                }
                Words {
                    anchors { left: sign.right; right: go.left; verticalCenter: parent.verticalCenter }
                    visible: root.lock.length === 0 || root.lock.busy
                    text: root.lock.busy ? Translation.tr("Checking…") : root.lock.prompt
                    size: 15 / Look.k
                    color: root.lock.alarm ? Look.danger : Look.second
                }
                LockDots {
                    anchors { left: sign.right; right: go.left; top: parent.top; bottom: parent.bottom }
                    centered: false
                    length: root.lock.busy ? 0 : root.lock.length
                    spacing: 8
                    dot: Rectangle {
                        id: mark
                        width: 9; height: 9; radius: 4.5; color: Look.ink
                        Anim { running: true; target: mark; property: "opacity"; from: 0; to: 1; type: Anim.DefaultEffects }
                    }
                }
                Key { activeFocusOnTab: false; id: go; anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter } implicitWidth: 38; implicitHeight: 38; icon: "arrow_forward"; name: Translation.tr("Unlock"); on: root.lock.length > 0; onPressed: root.lock.submit() }
            }
            Words {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.lock.length > 0 ? root.lock.message : ""
                size: 13 / Look.k
                color: Look.danger
            }
        }

        Rectangle { x: 28; y: parent.height - 92; width: parent.width - 56; height: 1; color: Look.line; opacity: root.words }
        Item {
            id: rail
            visible: opacity > 0
            opacity: root.words
            x: 28; y: parent.height - 78
            width: parent.width - 56
            height: 64
            readonly property var media: root.lock.media
            Row {
                visible: rail.media !== null
                anchors.verticalCenter: parent.verticalCenter
                spacing: 14
                Art { anchors.verticalCenter: parent.verticalCenter; width: 48; height: 48; radius: 13 }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(210, Math.max(title.implicitWidth, artist.implicitWidth))
                    spacing: 1
                    Words { id: title; width: parent.width; text: rail.media?.title ?? ""; size: 15 / Look.k; font.weight: Font.Medium }
                    Words { id: artist; width: parent.width; visible: text !== ""; text: rail.media?.artist ?? ""; size: 13 / Look.k; color: Look.second }
                }
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    Key { activeFocusOnTab: false; icon: "skip_previous"; name: Translation.tr("Previous"); bare: true; enabled: rail.media?.canPrevious ?? false; onPressed: root.lock.previousSong() }
                    Key { activeFocusOnTab: false; icon: rail.media?.playing ? "pause" : "play_arrow"; name: rail.media?.playing ? Translation.tr("Pause") : Translation.tr("Play"); on: true; onPressed: root.lock.toggleSong() }
                    Key { activeFocusOnTab: false; icon: "skip_next"; name: Translation.tr("Next"); bare: true; enabled: rail.media?.canNext ?? false; onPressed: root.lock.nextSong() }
                }
            }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 20
                Row {
                    visible: root.lock.notifications > 0
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 7
                    Icon { anchors.verticalCenter: parent.verticalCenter; text: "notifications"; size: 19 }
                    Words {
                        anchors.verticalCenter: parent.verticalCenter
                        readonly property var last: root.lock.notices[0] ?? null
                        width: Math.min(implicitWidth, 190)
                        text: last ? [last.app, last.text].filter(t => t).join(": ") + (root.lock.notifications > 1 ? `  +${root.lock.notifications - 1}` : "") : root.lock.notifications
                        size: 14 / Look.k
                    }
                }
                Words { visible: text !== ""; anchors.verticalCenter: parent.verticalCenter; text: root.lock.layout; size: 14 / Look.k; font.weight: Font.Medium; color: Look.second }
                Row {
                    visible: root.lock.battery !== null
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 7
                    readonly property color tone: root.lock.battery?.low ? Look.danger : Look.ink
                    Icon { anchors.verticalCenter: parent.verticalCenter; text: root.lock.battery?.charging ? "bolt" : root.lock.battery?.plugged ? "power" : Icons.getBatteryIcon(root.lock.battery?.percent ?? 0); size: 19; color: parent.tone }
                    Words { anchors.verticalCenter: parent.verticalCenter; text: `${root.lock.battery?.percent ?? 0}%`; figures: true; size: 14 / Look.k; color: parent.tone }
                }
                Key { activeFocusOnTab: false; id: powerKey; anchors.verticalCenter: parent.verticalCenter; implicitWidth: 40; implicitHeight: 40; icon: "power_settings_new"; name: Translation.tr("Power"); on: root.lock.powerOpen || root.lock.powerFocus || root.lock.action !== ""; onPressed: root.lock.openPower() }
            }
        }
    }
}
