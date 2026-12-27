// The panes and their drawings are from iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only (families/ansi).
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets.shake
import qs.modules.ii.lock
import "Skies.js" as Skies
import "."

// A console that asks for the password: the time in large letters, the login below it, and what is going on in three panes.
Item {
    id: root
    required property LockState lock
    readonly property bool followsSong: true
    readonly property Item field: ask
    readonly property Item clock: figures
    readonly property Item power: powerKey

    // the board is laid out in cells and enlarged as a whole
    readonly property real zoom: Math.min(2, Math.max(0.85, Math.round(Math.min(width / 1400, height / 790) * Tui.cw) / Tui.cw))
    readonly property int cols: 106
    readonly property color bad: root.lock.alarm || root.lock.wrong ? Tui.red : root.lock.capsLock ? Tui.yellow : Tui.accent
    readonly property bool beat: root.lock.still || pulse.on
    Timer { id: pulse; property bool on: true; interval: 600; repeat: true; running: root.visible && root.lock.here && !root.lock.still; onTriggered: on = !on; onRunningChanged: on = true }

    Rectangle { anchors.fill: parent; color: Qt.alpha(Tui.bg, Tui.dark ? 0.5 : 0.35); opacity: root.lock.rise(0) * (1 - root.lock.fall(0)) }

    Item {
        id: board
        width: root.cols * Tui.cw
        height: login.visible ? foot.y + foot.height : time.height
        x: Math.round((parent.width - width * scale) / 2)
        y: Math.round((parent.height - line.height * root.zoom - height * scale) / 2)
        scale: root.zoom
        transformOrigin: Item.TopLeft

        component Part: Pane {
            property int turn: 0
            opacity: root.lock.rise(turn) * (1 - root.lock.fall(turn))
            transform: Translate { y: Math.round((14 * (1 - root.lock.rise(turn)) - 10 * root.lock.fall(turn)) / 2) * 2 }
        }

        Part {
            id: time
            turn: 0
            width: parent.width
            height: 12 * Tui.ch
            lit: true
            title: Tui.say(Translation.tr("Clock"))
            status: [Tui.say(root.lock.half), Tui.say(Translation.tr("Locked"))].filter(x => x !== "").join("  ")
            Column {
                anchors.centerIn: parent
                spacing: Math.round(Tui.ch / 2)
                Item { // drawn at its real size, so that the blocks keep their sharp edges
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: figures.width / root.zoom
                    height: figures.height / root.zoom
                    Big { id: figures; text: root.lock.figures; size: Math.max(1, Math.round(2.6 * root.zoom)); scale: 1 / root.zoom; transformOrigin: Item.TopLeft }
                }
                T { anchors.horizontalCenter: parent.horizontalCenter; text: Tui.say(Qt.locale().toString(root.lock.now, "dddd d MMMM yyyy")); color: Tui.soft }
                T { visible: root.lock.remote !== ""; anchors.horizontalCenter: parent.horizontalCenter; text: "<> " + Tui.say(root.lock.remote); color: Tui.magenta }
            }
        }

        Part {
            id: login
            turn: 1
            visible: root.lock.here
            y: time.height + 16
            width: parent.width
            height: 9 * Tui.ch
            lit: true
            tone: root.bad
            title: Tui.say(Translation.tr("Login"))
            status: root.lock.finger === "" ? "" : Tui.say({ scanning: Translation.tr("Fingerprint ready"), failed: Translation.tr("Fingerprint not recognised"), success: Translation.tr("Fingerprint recognised"), lockedOut: Translation.tr("Fingerprint off") }[root.lock.finger] ?? "")
            Column {
                y: Math.round(Tui.ch / 2)
                width: parent.width
                T { width: parent.width; text: Tui.say(`nexusos  ${SystemInfo.distroName}  tty1`); color: Tui.dim }
                Item { width: 1; height: Tui.ch }
                Row {
                    T { text: "nexusos login: "; color: Tui.soft }
                    T { text: root.lock.user; color: Tui.accent; font.bold: true }
                }
                Row {
                    id: ask
                    transform: Translate { id: aside }
                    readonly property string label: Tui.say({ shutdown: Translation.tr("Password to shut down"), restart: Translation.tr("Password to restart"), firmware: Translation.tr("Password to restart to firmware") }[root.lock.action] ?? Translation.tr("Password")) + ": "
                    readonly property int room: root.cols - label.length - 6
                    T { text: ask.label; color: root.lock.action !== "" ? Tui.yellow : Tui.soft }
                    T { text: "*".repeat(Math.min(root.lock.length, ask.room)); color: Tui.fg; font.bold: true }
                    Rectangle { width: Tui.cw; height: Tui.ch; color: root.lock.wrong ? Tui.red : Tui.fg; opacity: root.lock.busy || root.beat ? 1 : 0; visible: !root.lock.busy }
                    T { visible: root.lock.busy; text: spin.frames[spin.at] + "  " + Tui.say(Translation.tr("Checking…")); color: Tui.accent
                        Timer { id: spin; property int at: 0; readonly property var frames: ["|", "/", "-", "\\"]; interval: 120; repeat: true; running: root.lock.busy && root.visible; onTriggered: at = (at + 1) % 4 }
                    }
                }
                Shake { id: no; target: aside }
                Connections { target: root.lock; function onRefused() { no.play(); } function onFingerRefused() { no.play(); } }
                T {
                    readonly property string news: root.lock.action !== "" && !root.lock.alarm && !root.lock.capsLock ? "" : root.lock.message // the label asks for it already
                    width: parent.width
                    text: root.lock.leaving ? Tui.say(Translation.tr("Welcome back")) : news !== "" ? "! " + Tui.say(news)
                        : Tui.say(["scanning", "idle"].includes(root.lock.finger) ? Translation.tr("Touch the sensor or type your password") : Translation.tr("Type your password"))
                    color: root.lock.leaving ? Tui.green : news !== "" ? root.bad : Tui.dim
                    opacity: root.lock.length > 0 && news === "" && !root.lock.leaving ? 0 : 1
                }
            }
        }

        Row {
            id: foot
            visible: root.lock.here
            y: login.y + login.height + 16
            spacing: 16
            readonly property var parts: [sky.visible, song.visible, mail.visible].filter(v => v).length
            readonly property int each: (board.width - (parts - 1) * spacing) / Math.max(1, parts)
            readonly property int tall: 7 * Tui.ch + 8
            Part {
                id: sky
                turn: 2
                visible: root.lock.weather !== null
                width: foot.each; height: foot.tall
                title: Tui.say(Translation.tr("Weather"))
                readonly property var art: Skies.of(Weather.condition.kind, Weather.isNight)
                Row {
                    spacing: Tui.cw
                    Column { Repeater { model: sky.art.art; T { required property string modelData; width: Tui.cw * 13; text: modelData; color: Tui.hues[sky.art.hue]; elide: Text.ElideNone } } }
                    Column {
                        y: Tui.ch
                        width: (sky.cols - 14) * Tui.cw
                        T { width: parent.width; text: root.lock.weather?.temp ?? ""; font.bold: true }
                        T { width: parent.width; height: 2 * Tui.ch; wrapMode: Text.WordWrap; maximumLineCount: 2; verticalAlignment: Text.AlignTop; text: Tui.say(root.lock.weather?.text); color: Tui.soft }
                    }
                }
            }
            Part {
                id: song
                turn: 3
                readonly property var media: root.lock.media
                visible: media !== null
                width: foot.each; height: foot.tall
                title: Tui.say(Translation.tr("Music"))
                Pixels { id: cover; visible: (song.media?.art ?? "") !== ""; width: 11 * Tui.cw; height: song.rows * Tui.ch; cells: 14; source: song.media?.art ?? "" }
                Column {
                    x: cover.visible ? 12 * Tui.cw : 0
                    width: song.cols * Tui.cw - x
                    T { width: parent.width; text: song.media?.title ?? ""; font.bold: true }
                    T { width: parent.width; text: song.media?.artist ?? ""; color: Tui.accent }
                    Item { width: 1; height: Tui.ch }
                    Gauge { width: Tui.cols(parent.width) * Tui.cw; value: root.lock.songLength > 0 ? root.lock.songPosition / root.lock.songLength : 0; opacity: root.lock.songLength > 0 ? 1 : 0 }
                    Row {
                        Do { say: "<<"; name: Translation.tr("Previous"); enabled: song.media?.canPrevious ?? false; onPressed: root.lock.previousSong() }
                        Do { say: song.media?.playing ? "||" : "|>"; on: true; name: song.media?.playing ? Translation.tr("Pause") : Translation.tr("Play"); onPressed: root.lock.toggleSong() }
                        Do { say: ">>"; name: Translation.tr("Next"); enabled: song.media?.canNext ?? false; onPressed: root.lock.nextSong() }
                    }
                }
            }
            Part {
                id: mail
                turn: 4
                visible: root.lock.notifications >= 0
                width: foot.each; height: foot.tall
                title: Tui.say(Translation.tr("Notifications"))
                status: root.lock.notices.length > 0 ? String(root.lock.notifications) : ""
                T {
                    visible: root.lock.notices.length === 0
                    anchors.centerIn: parent
                    text: root.lock.notifications === 0 ? Tui.say(Translation.tr("All caught up"))
                        : root.lock.notifications === 1 ? Tui.say(Translation.tr("1 notification")) : Tui.say(Translation.tr("%1 notifications").arg(root.lock.notifications))
                    color: root.lock.notifications > 0 ? Tui.accent : Tui.dim
                }
                Column {
                    width: parent.width
                    Repeater {
                        model: root.lock.notices
                        Column {
                            id: notice
                            required property var modelData
                            width: parent.width
                            T { width: parent.width; text: "- " + Tui.say(notice.modelData.app); color: Tui.accent }
                            T { width: parent.width; text: "  " + notice.modelData.text }
                        }
                    }
                }
            }
        }
    }

    Rectangle { // the line at the foot of the screen
        id: line
        anchors { left: parent.left; bottom: parent.bottom }
        width: parent.width / scale
        height: Tui.ch + 8
        scale: root.zoom
        transformOrigin: Item.BottomLeft
        color: Tui.ground
        opacity: root.lock.rise(0) * (1 - root.lock.fall(0))
        Row {
            x: Tui.cw
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tui.cw
            Rectangle { width: name.implicitWidth + 2 * Tui.cw; height: Tui.ch; color: Tui.accent; T { id: name; x: Tui.cw; text: "nexus"; font.bold: true; color: Tui.overAccent } }
            T { text: Tui.say(Translation.tr("Locked")); color: Tui.soft }
        }
        Row {
            visible: root.lock.here
            anchors { right: parent.right; rightMargin: Tui.cw; verticalCenter: parent.verticalCenter }
            spacing: Tui.cw
            T { visible: root.lock.capsLock; text: "caps"; color: Tui.yellow; font.bold: true }
            T { visible: root.lock.layout !== ""; text: "keys " + Tui.say(root.lock.layout); color: Tui.soft }
            T { visible: root.lock.battery !== null; text: `bat ${root.lock.battery?.percent ?? 0}%${root.lock.battery?.charging || root.lock.battery?.plugged ? "+" : ""}`; color: root.lock.battery?.low ? Tui.red : root.lock.battery?.charging ? Tui.green : Tui.soft }
            Do { id: enterKey; say: Tui.say(Translation.tr("Unlock")); enabled: root.lock.length > 0; onPressed: root.lock.submit() }
            Do { id: powerKey; say: Tui.say(Translation.tr("Power")); on: root.lock.powerOpen || root.lock.powerFocus || root.lock.action !== ""; onPressed: root.lock.openPower() }
        }
    }
}
