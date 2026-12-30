// The arch and the digits are from end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0),
// modules/ii/background/CenteredWallpaper.qml and widgets/clock/PixelClock.qml
pragma ComponentBehavior: Bound
import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.ii.lock
import "../../shapes/faces"
import "../../shapes/lock"
import "../../shapes/parts"
import "../faces"

// The wallpaper in its arch over a dark copy of itself, the heavy digits across the top of it, glass cards on both sides
// and the password at its foot.
Item {
    id: root
    required property LockState lock
    readonly property Item field: ask
    readonly property Item clock: time
    readonly property Item power: powerKey

    readonly property real k: Math.min(1.5, Math.max(0.68, Math.min(width / 1920, height / 1080)))
    function u(v: real): int { return Math.round(v * root.k); }
    component Say: StyledText { shouldUseNumberFont: false; elide: Text.ElideRight; textFormat: Text.PlainText; color: Appearance.colors.colOnLayer1; font { pixelSize: root.u(16); weight: Font.Medium } }

    Scene {
        id: scene
        anchors.fill: parent
        shape: root.lock.wrong ? MaterialShape.Shape.Cookie12Sided : root.lock.leaving ? MaterialShape.Shape.Circle : MaterialShape.Shape.Ghostish
        share: 0.66
        lift: -root.u(34)
        dim: 0.78
        opacity: Math.min(1, root.lock.enter * 2) * (1 - root.lock.leave)
    }
    readonly property real reach: height * scene.share / 2
    readonly property real middle: height / 2 - scene.lift

    component Part: Item {
        property int turn: 0
        opacity: root.lock.rise(turn) * (1 - root.lock.fall(turn))
    }

    // ---- the time
    Part {
        id: time
        turn: 1
        width: root.u(610); height: root.u(230)
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(root.middle - root.reach - height * 0.42)
        scale: 0.9 + 0.1 * root.lock.rise(1) - 0.06 * root.lock.fall(1)
        DigitsFace { anchors.fill: parent }
    }
    Rectangle {
        id: day
        anchors.horizontalCenter: parent.horizontalCenter
        y: time.y + time.height + root.u(2)
        width: dayText.implicitWidth + root.u(40); height: root.u(42); radius: height / 2
        color: Appearance.colors.colTertiaryContainer
        opacity: root.lock.rise(2) * (1 - root.lock.fall(2))
        Say { id: dayText; anchors.centerIn: parent; text: [Qt.locale().toString(root.lock.now, "dddd d MMMM"), root.lock.half].filter(t => t !== "").join("  ·  "); color: Appearance.colors.colOnTertiaryContainer; font.pixelSize: root.u(17) }
    }

    // ---- the cards
    component Pane: Card {
        id: pane
        property int turn: 2
        property real from: -40
        color: Appearance.colors.colLayer1Base
        radius: root.u(28)
        opacity: root.lock.rise(turn) * (1 - root.lock.fall(turn))
        transform: Translate { x: root.u(pane.from) * (1 - root.lock.rise(pane.turn)) }
    }
    readonly property int cardW: Math.min(u(400), Math.round(width / 2 - reach - u(90)))
    readonly property real leftX: Math.round((width / 2 - reach - cardW) / 2)
    Column {
        visible: root.lock.here
        x: root.leftX
        y: Math.round(root.middle - height / 2)
        width: root.cardW
        spacing: root.u(16)
        Pane {
            width: parent.width; height: root.u(118)
            Avatar { id: avatar; x: root.u(20); anchors.verticalCenter: parent.verticalCenter; width: root.u(78); height: width }
            Column {
                anchors { left: avatar.right; leftMargin: root.u(18); right: parent.right; rightMargin: root.u(18); verticalCenter: parent.verticalCenter }
                Say { width: parent.width; text: root.lock.user; font { pixelSize: root.u(22); weight: Font.Bold } }
                Say { width: parent.width; text: Translation.tr("Locked"); color: Appearance.colors.colSubtext; font.pixelSize: root.u(15) }
            }
        }
        Pane {
            id: song
            readonly property var media: root.lock.media
            visible: media !== null
            turn: 3
            width: parent.width; height: root.u(178)
            Art { id: cover; x: root.u(16); y: x; width: root.u(146); height: width; radius: root.u(18); source: song.media?.art ?? "" }
            Column {
                anchors { left: cover.right; leftMargin: root.u(16); right: parent.right; rightMargin: root.u(14); verticalCenter: parent.verticalCenter }
                spacing: root.u(2)
                Say { width: parent.width; text: song.media?.title ?? ""; font { pixelSize: root.u(18); weight: Font.Bold } }
                Say { width: parent.width; text: song.media?.artist ?? ""; color: Appearance.colors.colSubtext; font.pixelSize: root.u(14) }
                Row {
                    topPadding: root.u(12)
                    spacing: root.u(6)
                    Tap { side: root.u(44); symbol: "skip_previous"; name: Translation.tr("Previous"); enabled: song.media?.canPrevious ?? false; onPressed: root.lock.previousSong() }
                    Tap { side: root.u(48); shape: song.media?.playing ? MaterialShape.Shape.Cookie9Sided : MaterialShape.Shape.Circle; on: true; symbol: song.media?.playing ? "pause" : "play_arrow"; name: song.media?.playing ? Translation.tr("Pause") : Translation.tr("Play"); onPressed: root.lock.toggleSong() }
                    Tap { side: root.u(44); symbol: "skip_next"; name: Translation.tr("Next"); enabled: song.media?.canNext ?? false; onPressed: root.lock.nextSong() }
                }
            }
        }
    }
    Column {
        visible: root.lock.here
        x: root.width - root.leftX - root.cardW
        y: Math.round(root.middle - height / 2)
        width: root.cardW
        spacing: root.u(16)
        Pane {
            visible: root.lock.weather !== null
            from: 40
            width: parent.width; height: root.u(118)
            MaterialShapeWrappedMaterialSymbol { id: cloud; x: root.u(20); anchors.verticalCenter: parent.verticalCenter; shape: MaterialShape.Shape.Clover4Leaf; text: root.lock.weather?.icon ?? ""; iconSize: root.u(42); padding: root.u(17); color: Appearance.colors.colPrimary; colSymbol: Appearance.colors.colOnPrimary }
            Column {
                anchors { left: cloud.right; leftMargin: root.u(18); right: parent.right; rightMargin: root.u(18); verticalCenter: parent.verticalCenter }
                Say { text: root.lock.weather?.temp ?? ""; font { pixelSize: root.u(28); weight: Font.Bold } }
                Say { width: parent.width; text: root.lock.weather?.text ?? ""; color: Appearance.colors.colSubtext; font.pixelSize: root.u(15) }
            }
        }
        Pane {
            visible: root.lock.notifications >= 0
            turn: 3
            from: 40
            width: parent.width; height: root.u(178)
            Column {
                anchors.centerIn: parent
                visible: root.lock.notices.length === 0
                spacing: root.u(10)
                MaterialShapeWrappedMaterialSymbol {
                    anchors.horizontalCenter: parent.horizontalCenter
                    shape: MaterialShape.Shape.Cookie9Sided
                    text: root.lock.notifications > 0 ? "notifications_unread" : "notifications"
                    iconSize: root.u(36); padding: root.u(16)
                    color: root.lock.notifications > 0 ? Appearance.colors.colTertiary : Appearance.colors.colSecondaryContainer
                    colSymbol: root.lock.notifications > 0 ? Appearance.colors.colOnTertiary : Appearance.colors.colOnSecondaryContainer
                }
                Say { anchors.horizontalCenter: parent.horizontalCenter; text: root.lock.notifications === 0 ? Translation.tr("All caught up") : root.lock.notifications === 1 ? Translation.tr("1 notification") : Translation.tr("%1 notifications").arg(root.lock.notifications) }
            }
            Column {
                anchors { left: parent.left; right: parent.right; margins: root.u(20); verticalCenter: parent.verticalCenter }
                spacing: root.u(8)
                Repeater {
                    model: root.lock.notices
                    Column {
                        id: notice
                        required property var modelData
                        width: parent.width
                        Say { width: parent.width; text: notice.modelData.app; font.pixelSize: root.u(13); color: Appearance.colors.colPrimary }
                        Say { width: parent.width; text: notice.modelData.text }
                    }
                }
            }
        }
    }

    // ---- the password
    Part {
        id: ask
        visible: root.lock.here
        turn: 2
        width: root.u(420); height: root.u(66)
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(root.middle + root.reach * 0.72)
        StyledRectangularShadow { target: box }
        Field { id: box; lock: root.lock; unit: root.k }
    }
    Rectangle {
        readonly property bool warns: root.lock.length > 0 && root.lock.message !== ""
        readonly property string text: warns ? root.lock.message : root.lock.remote
        visible: text !== ""
        opacity: root.lock.rise(3) * (1 - root.lock.fall(3))
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.lock.here ? ask.y - height - root.u(12) : day.y + day.height + root.u(12)
        width: note.implicitWidth + root.u(32); height: root.u(36); radius: height / 2
        color: warns ? Appearance.colors.colErrorContainer : Appearance.colors.colTertiaryContainer
        Say { id: note; anchors.centerIn: parent; text: parent.text; font.pixelSize: root.u(15); color: parent.warns ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnTertiaryContainer }
    }

    Pane { // the corner
        visible: root.lock.here
        turn: 4
        from: 40
        anchors { right: parent.right; bottom: parent.bottom; margins: root.u(26) }
        width: facts.implicitWidth + root.u(30); height: root.u(62)
        radius: height / 2
        Row {
            id: facts
            anchors { right: parent.right; rightMargin: root.u(8); verticalCenter: parent.verticalCenter }
            spacing: root.u(14)
            Say { visible: text !== ""; anchors.verticalCenter: parent.verticalCenter; text: root.lock.layout }
            Row {
                visible: root.lock.battery !== null
                anchors.verticalCenter: parent.verticalCenter
                spacing: root.u(5)
                readonly property color tone: root.lock.battery?.low ? Appearance.colors.colError : Appearance.colors.colOnLayer1
                MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: root.lock.battery?.charging ? "bolt" : root.lock.battery?.plugged ? "power" : Icons.getBatteryIcon(root.lock.battery?.percent ?? 0); fill: 1; iconSize: root.u(21); color: parent.tone }
                Say { anchors.verticalCenter: parent.verticalCenter; text: `${root.lock.battery?.percent ?? 0}%`; color: parent.tone }
            }
            Tap { id: powerKey; side: root.u(46); shape: MaterialShape.Shape.Cookie4Sided; symbol: "power_settings_new"; name: Translation.tr("Power"); on: root.lock.powerOpen || root.lock.powerFocus || root.lock.action !== ""; onPressed: root.lock.openPower() }
        }
    }
}
