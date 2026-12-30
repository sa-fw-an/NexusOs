// From impasto (github.com/andreumassanet/impasto), lock/LockSurface.qml, LockIsland.qml, LockAccount.qml, LockMedia.qml. GPL-3.0.
pragma ComponentBehavior: Bound
import QtQuick
import qs.services
import qs.modules.common as Common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.widgets.shake
import qs.modules.ii.lock
import "../../shapes/faces" as Shapes
import "../components"
import "../sticker"
import "../theme"
import "."

// The black island holds the padlock, the time is cut out of paper, and the rest is stuck around it. A touch lifts the
// time and brings the black pill with the account, which stretches for the password.
Item {
    id: root
    required property LockState lock
    readonly property Item field: pill
    readonly property Item clock: figures
    readonly property Item power: powerKey

    readonly property real k: Math.min(1.5, Math.max(0.68, Math.min(width / 1920, height / 1080)))
    function u(v: real): int { return Math.round(v * root.k); }
    readonly property bool awake: root.lock.here && !root.lock.resting
    property real open: root.awake ? 1 : 0
    Behavior on open { Anim { type: Anim.SlowSpatial } }
    readonly property bool bad: root.lock.alarm || root.lock.wrong
    readonly property var hues: [Theme.accent, Theme.red, Theme.yellow, Theme.green, Theme.blue]

    component Word: Text { color: Theme.text; font { family: Theme.fontFamily; pixelSize: root.u(15); weight: Font.Medium } elide: Text.ElideRight; textFormat: Text.PlainText }
    // stuck on one after the other: a little too large at first, then pressed flat
    component Stuck: Item {
        id: stuck
        property int turn: 0
        readonly property real there: root.lock.rise(turn)
        opacity: Math.min(1, there * 1.6) * (1 - root.lock.fall(turn))
        scale: 1.25 - 0.25 * there - 0.15 * root.lock.fall(turn)
        rotation: 7 * (1 - there) * (turn % 2 ? 1 : -1)
    }

    // ---- the island
    Item {
        id: island
        readonly property string news: root.lock.leaving ? Translation.tr("Welcome back") : root.lock.busy ? Translation.tr("Checking…") : root.lock.message !== "" ? root.lock.message : root.lock.remote
        readonly property color tone: root.lock.leaving ? Theme.indicatorGood : root.bad ? Theme.indicatorBad : root.lock.capsLock && root.lock.message !== "" ? Theme.indicatorWarn : Theme.text
        anchors.horizontalCenter: parent.horizontalCenter
        y: -height * (1 - root.lock.rise(0)) - height * root.lock.fall(0)
        width: Math.max(root.u(150), says.implicitWidth + root.u(92))
        height: root.u(news !== "" ? 58 : 46)
        Behavior on width { Anim { type: Anim.DefaultSpatial } }
        Behavior on height { Anim { type: Anim.DefaultSpatial } }
        Rectangle { anchors.fill: parent; color: Theme.island; bottomLeftRadius: root.u(20); bottomRightRadius: root.u(20) }
        NotchFillet { anchors.right: parent.left; mirrored: true }
        NotchFillet { anchors.left: parent.right }
        Padlock { id: padlock; x: root.u(24); anchors.verticalCenter: parent.verticalCenter; scale: root.k; opened: root.lock.leaving; tint: island.tone }
        Word { id: says; anchors { left: padlock.right; leftMargin: root.u(16); verticalCenter: parent.verticalCenter } text: island.news !== "" ? island.news : Translation.tr("Locked"); color: island.tone; font.weight: Font.DemiBold }
    }

    // ---- the time
    Stuck {
        id: time
        readonly property real tall: root.u(250) * (1 - 0.18 * root.open)
        turn: 1
        width: figures.width
        height: tall
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * (0.34 - 0.2 * root.open))
        Row {
            id: figures
            anchors.verticalCenter: parent.verticalCenter
            spacing: -time.tall * 0.08
            Repeater {
                model: 5
                Cut {
                    id: figure
                    required property int index
                    readonly property string sign: root.lock.figures[index] ?? ""
                    readonly property bool colon: sign === ":"
                    Tone { id: tone; hue: root.hues[figure.index] }
                    anchors.verticalCenter: parent?.verticalCenter
                    width: time.tall * (colon ? 0.36 : 0.76)
                    height: time.tall * (colon ? 0.58 : 1)
                    shape: "soft"
                    seed: "clock" + index
                    fill: tone.fill
                    Text { anchors.centerIn: parent; text: figure.sign; font { family: Theme.fontFamily; pixelSize: Math.round(time.tall * (figure.colon ? 0.4 : 0.66)); weight: Font.Bold } color: tone.deep }
                }
            }
        }
        Tag {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height - root.u(4)
            seed: "date"
            hue: Theme.stickerPaper
            reading: [Tr.date(root.lock.now, "dddd d MMMM"), root.lock.half].filter(t => t !== "").join("  ·  ")
            size: 1.25 * root.k
            room: root.u(600)
        }
    }

    // ---- around it
    Stuck {
        turn: 2
        visible: root.lock.here && root.lock.weather !== null
        x: Math.round(parent.width * 0.13) - width / 2
        y: Math.round(parent.height * 0.3)
        width: root.u(200); height: width
        Tone { id: sun; hue: Theme.yellow }
        Cut {
            anchors.fill: parent
            shape: "cookie"
            seed: "weather"
            fill: sun.fill
            Column {
                anchors.centerIn: parent
                MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: root.lock.weather?.icon ?? ""; fill: 1; iconSize: root.u(62); color: sun.deep }
                Word { anchors.horizontalCenter: parent.horizontalCenter; text: root.lock.weather?.temp ?? ""; color: sun.deep; font { pixelSize: root.u(34); weight: Font.Bold } }
            }
        }
        Tag { anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - height * 0.45; seed: "weather words"; hue: Theme.stickerPaper; reading: root.lock.weather?.text ?? ""; size: 0.9 * root.k; room: root.u(260) }
    }
    Stuck {
        turn: 3
        visible: root.lock.here && root.lock.notifications > 0
        x: Math.round(parent.width * 0.87) - width / 2
        y: Math.round(parent.height * 0.32)
        width: root.u(160); height: width
        Tone { id: mail; hue: Theme.red }
        Cut {
            anchors.fill: parent
            seed: "mail"
            fill: mail.fill
            Column {
                anchors.centerIn: parent
                MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: "notifications"; fill: 1; iconSize: root.u(46); color: mail.deep }
                Word { anchors.horizontalCenter: parent.horizontalCenter; text: root.lock.notifications; color: mail.deep; font { pixelSize: root.u(34); weight: Font.Bold } }
            }
        }
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height - root.u(18)
            spacing: root.u(6)
            Repeater {
                model: root.lock.notices
                Tag { required property var modelData; anchors.horizontalCenter: parent.horizontalCenter; seed: modelData.app; hue: Theme.stickerPaper; reading: modelData.text || modelData.app; note: modelData.text ? modelData.app : ""; size: 0.8 * root.k; room: root.u(280) }
            }
        }
    }

    // ---- what plays
    Stuck {
        id: song
        readonly property var media: root.lock.media
        turn: 3
        visible: root.lock.here && media !== null
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * (0.68 - 0.21 * root.open))
        width: root.u(560); height: root.u(196)
        Cut {
            id: cover
            width: root.u(190); height: width
            shape: "soft"
            seed: "cover!"
            CoverArt { anchors { fill: parent; margins: cover.edge } }
        }
        Tag { id: title; x: cover.width + root.u(6); y: root.u(18); seed: "song"; hue: Theme.blue; reading: song.media?.title ?? ""; note: song.media?.artist ?? ""; size: 1.1 * root.k; room: root.u(350) }
        Row {
            x: cover.width + root.u(22)
            y: title.y + title.height + root.u(12)
            spacing: root.u(10)
            Button { symbol: "skip_previous"; hue: Theme.yellow; name: Translation.tr("Previous"); enabled: song.media?.canPrevious ?? false; onPressed: root.lock.previousSong() }
            Button { symbol: song.media?.playing ? "pause" : "play_arrow"; hue: Theme.red; name: song.media?.playing ? Translation.tr("Pause") : Translation.tr("Play"); onPressed: root.lock.toggleSong() }
            Button { symbol: "skip_next"; hue: Theme.green; name: Translation.tr("Next"); enabled: song.media?.canNext ?? false; onPressed: root.lock.nextSong() }
        }
    }
    component Button: Cut {
        id: button
        property string symbol: ""
        property string name: ""
        property color hue: Theme.accent
        signal pressed()
        Tone { id: shade; hue: button.hue }
        width: root.u(54); height: width
        fill: shade.fill
        opacity: enabled ? 1 : 0.5
        scale: area.pressed ? 0.9 : area.containsMouse ? 1.08 : 1
        Behavior on scale { Anim { type: Anim.FastSpatial } }
        MaterialSymbol { anchors.centerIn: parent; text: button.symbol; fill: 1; iconSize: root.u(28); color: shade.deep }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: button.pressed() }
        Accessible.role: Accessible.Button
        Accessible.name: button.name
        Accessible.onPressAction: button.pressed()
    }

    // ---- the account, and the password in it
    Rectangle {
        id: pill
        readonly property bool stretched: root.lock.length > 0 || root.lock.busy || root.bad || root.lock.prompt !== Translation.tr("Enter password")
        visible: root.lock.here && opacity > 0
        opacity: Math.max(0, root.open * 1.5 - 0.5) * (1 - root.lock.fall(2))
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * 0.75) + root.u(50) * (1 - root.open)
        width: stretched ? root.u(420) : Math.min(root.u(420), who.implicitWidth + end.implicitWidth + root.u(100))
        height: root.u(64)
        radius: height / 2
        color: Theme.island
        border { width: root.bad ? 2 : 1; color: root.bad ? Theme.indicatorBad : Theme.border }
        Behavior on width { Anim { type: Anim.DefaultSpatial } }
        transform: Translate { id: aside }
        Shake { id: no; target: aside }
        Connections { target: root.lock; function onRefused() { no.play(); } function onFingerRefused() { finger.item?.fail(); } }
        Shapes.Avatar { id: avatar; x: root.u(8); anchors.verticalCenter: parent.verticalCenter; width: root.u(48); height: width }
        Word {
            id: who
            anchors { left: avatar.right; leftMargin: root.u(16); right: end.left; verticalCenter: parent.verticalCenter }
            visible: root.lock.length === 0 || root.lock.busy
            text: root.lock.busy ? Translation.tr("Checking…") : pill.stretched ? root.lock.prompt : Translation.tr("Enter password")
            color: root.bad ? Theme.indicatorBad : Theme.text
            font.pixelSize: root.u(17)
        }
        LockDots {
            anchors { left: avatar.right; leftMargin: root.u(16); right: end.left; top: parent.top; bottom: parent.bottom }
            centered: false
            length: root.lock.busy ? 0 : root.lock.length
            spacing: root.u(6)
            dot: Rectangle { // in the colours of the time
                id: mark
                width: root.u(16); height: width; radius: width / 2
                color: root.hues[(parent?.place ?? 0) % 5]
                border { width: root.u(2.5); color: Theme.stickerPaper }
                Anim { running: true; target: mark; property: "scale"; from: 1.8; to: 1; type: Anim.FastSpatial }
            }
        }
        Row {
            id: end
            anchors { right: parent.right; rightMargin: root.u(8); verticalCenter: parent.verticalCenter }
            spacing: root.u(4)
            Loader {
                id: finger
                anchors.verticalCenter: parent.verticalCenter
                active: root.lock.finger !== "" && !root.lock.busy
                visible: active
                sourceComponent: FingerprintIndicator { size: root.u(40); iconSize: root.u(26); animate: !root.lock.still; fpState: root.lock.finger === "failed" ? "scanning" : root.lock.finger; colIcon: Theme.textMuted; colAccent: Theme.accentLine; colOnAccent: Theme.island; colError: Theme.indicatorBad }
            }
            MaterialLoadingIndicator { anchors.verticalCenter: parent.verticalCenter; visible: root.lock.busy; loading: visible; implicitSize: root.u(40) }
            Button { anchors.verticalCenter: parent.verticalCenter; width: root.u(48); symbol: "arrow_forward"; hue: root.lock.length > 0 ? Theme.green : Theme.stickerPaper; name: Translation.tr("Unlock"); shadow: false; onPressed: root.lock.submit() }
        }
    }

    // ---- the corners
    component Chip: Rectangle { height: root.u(46); radius: height / 2; color: Theme.island }
    Chip {
        id: powerKey
        visible: root.lock.here
        anchors { left: parent.left; bottom: parent.bottom; margins: root.u(28) }
        opacity: root.lock.rise(4) * (1 - root.lock.fall(4))
        readonly property bool on: root.lock.powerOpen || root.lock.powerFocus || root.lock.action !== ""
        width: powerRow.implicitWidth + root.u(36)
        color: on ? Theme.accent : powerArea.containsMouse ? Theme.surfaceHover : Theme.island
        Row {
            id: powerRow
            anchors.centerIn: parent
            spacing: root.u(9)
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: "power_settings_new"; iconSize: root.u(21); color: Theme.text }
            Word { anchors.verticalCenter: parent.verticalCenter; text: Translation.tr("Power") }
        }
        MouseArea { id: powerArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.lock.openPower() }
        Accessible.role: Accessible.Button
        Accessible.name: Translation.tr("Power")
        Accessible.onPressAction: root.lock.openPower()
    }
    Chip {
        visible: root.lock.here && (root.lock.battery !== null || root.lock.layout !== "")
        anchors { right: parent.right; bottom: parent.bottom; margins: root.u(28) }
        opacity: root.lock.rise(4) * (1 - root.lock.fall(4))
        width: state.implicitWidth + root.u(30)
        Row {
            id: state
            anchors.centerIn: parent
            spacing: root.u(12)
            Word { visible: text !== ""; anchors.verticalCenter: parent.verticalCenter; text: root.lock.layout; leftPadding: root.u(4) }
            RingIndicator {
                visible: root.lock.battery !== null
                anchors.verticalCenter: parent.verticalCenter
                width: root.u(30); height: width
                thickness: 2.5
                progress: (root.lock.battery?.percent ?? 0) / 100
                trackColor: Theme.indicatorDim
                fillColor: root.lock.battery?.low ? Theme.indicatorBad : Theme.indicatorGood
                MaterialSymbol { anchors.centerIn: parent; text: root.lock.battery?.charging ? "bolt" : root.lock.battery?.plugged ? "power" : Common.Icons.getBatteryIcon(root.lock.battery?.percent ?? 0); fill: 1; iconSize: root.u(15); color: Theme.text }
            }
            Word { visible: root.lock.battery !== null; anchors.verticalCenter: parent.verticalCenter; text: `${root.lock.battery?.percent ?? 0}%`; rightPadding: root.u(4) }
        }
    }
}
