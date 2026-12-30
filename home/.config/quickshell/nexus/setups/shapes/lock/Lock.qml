// The wallpaper in a shape is from end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/ii/background/CenteredWallpaper.qml
pragma ComponentBehavior: Bound
import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.ii.lock
import "../faces"
import "../parts"
import "."

// The wallpaper in one large shape on a plain ground. The shape is the lock's mood: it changes while you type, while the
// password is checked and when it is wrong. The time leans on it, the password sits on its lower edge.
Item {
    id: root
    required property LockState lock
    readonly property Item field: ask
    readonly property Item clock: figures
    readonly property Item power: powerKey

    readonly property real k: Math.min(1.5, Math.max(0.68, Math.min(width / 1920, height / 1080)))
    function u(v: real): int { return Math.round(v * root.k); }
    component Say: StyledText { shouldUseNumberFont: false; elide: Text.ElideRight; textFormat: Text.PlainText; font { pixelSize: root.u(16); weight: Font.Medium } }

    Scene {
        id: scene
        anchors.fill: parent
        opacity: Math.min(1, root.lock.enter * 2) * (1 - root.lock.leave)
        lift: root.u(30)
        share: 0.735
        shape: root.lock.leaving ? MaterialShape.Shape.Circle : root.lock.lockedOut ? MaterialShape.Shape.Square : root.lock.wrong || root.lock.finger === "failed" ? MaterialShape.Shape.Burst
            : root.lock.busy ? MaterialShape.Shape.Cookie12Sided : root.lock.length > 0 ? (root.lock.length % 2 ? MaterialShape.Shape.Cookie9Sided : MaterialShape.Shape.Cookie7Sided) : MaterialShape.Shape.Sunny
        scale: 0.86 + 0.14 * root.lock.rise(0) + 0.12 * root.lock.fall(0)
    }
    readonly property real middle: height / 2 - scene.lift
    readonly property real reach: height * scene.share / 2

    component Plate: MaterialShape { onVisibleChanged: if (visible) requestPaint() } // a Canvas is empty when it comes back
    // comes in with a turn
    component Part: Item {
        id: part
        property int turn: 0
        property real swing: 0
        opacity: Math.min(1, root.lock.rise(turn) * 1.5) * (1 - root.lock.fall(turn))
        scale: 0.6 + 0.4 * root.lock.rise(turn) - 0.2 * root.lock.fall(turn)
        rotation: swing * (1 - root.lock.rise(turn))
    }

    // ---- the time, on the upper left of the shape
    Part {
        id: time
        turn: 1
        swing: -60
        width: root.u(330); height: width
        x: root.lock.here ? Math.round(root.width / 2 - root.reach - width * 0.52) : Math.round((root.width - width) / 2)
        y: Math.round(root.middle - root.reach * 0.98)
        Plate { anchors.fill: parent; shape: MaterialShape.Shape.Cookie9Sided; color: Appearance.colors.colPrimaryContainer }
        Column {
            id: figures
            anchors.centerIn: parent
            spacing: -root.u(38)
            component Figure: Text { renderType: Text.CurveRendering; font { family: Appearance.font.family.expressive; weight: 900; pixelSize: root.u(134); variableAxes: ({ wght: 900 }) } }
            Figure { anchors.horizontalCenter: parent.horizontalCenter; text: root.lock.figures.split(":")[0]; color: Appearance.colors.colOnPrimaryContainer }
            Figure { anchors.horizontalCenter: parent.horizontalCenter; text: root.lock.figures.split(":")[1]; color: Appearance.colors.colPrimary }
        }
    }
    Part { // the day
        turn: 2
        swing: 50
        width: root.u(150); height: width
        x: time.x + time.width * 0.66
        y: time.y + time.height * 0.72
        Plate { anchors.fill: parent; shape: MaterialShape.Shape.Pill; color: Appearance.colors.colTertiaryContainer }
        Column {
            anchors.centerIn: parent
            spacing: -root.u(6)
            Say { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.locale().toString(root.lock.now, "ddd"); color: Appearance.colors.colOnTertiaryContainer }
            Say { anchors.horizontalCenter: parent.horizontalCenter; text: root.lock.now.getDate(); color: Appearance.colors.colOnTertiaryContainer; font { family: Appearance.font.family.expressive; pixelSize: root.u(56); weight: Font.Black } }
        }
    }
    Part {
        visible: root.lock.here && root.lock.weather !== null
        turn: 2
        swing: 70
        width: root.u(210); height: width
        x: Math.round(root.width / 2 + root.reach - width * 0.36)
        y: Math.round(root.middle - root.reach * 0.92)
        Plate { anchors.fill: parent; shape: MaterialShape.Shape.Clover4Leaf; color: Appearance.colors.colSecondaryContainer }
        Column {
            anchors.centerIn: parent
            MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: root.lock.weather?.icon ?? ""; fill: 1; iconSize: root.u(52); color: Appearance.colors.colOnSecondaryContainer }
            Say { anchors.horizontalCenter: parent.horizontalCenter; text: root.lock.weather?.temp ?? ""; color: Appearance.colors.colOnSecondaryContainer; font { pixelSize: root.u(30); weight: Font.Bold } }
        }
    }
    Part {
        id: bell
        visible: root.lock.here && root.lock.notifications > 0
        turn: 3
        swing: -70
        width: root.u(130); height: width
        x: Math.round(root.width / 2 + root.reach * 0.98)
        y: Math.round(root.middle + root.reach * 0.3)
        Plate { anchors.fill: parent; shape: MaterialShape.Shape.SoftBurst; color: Appearance.colors.colPrimary }
        Say { anchors.centerIn: parent; text: root.lock.notifications; color: Appearance.colors.colOnPrimary; font { family: Appearance.font.family.expressive; pixelSize: root.u(44); weight: Font.Black } }
    }
    Column {
        visible: bell.visible && root.lock.notices.length > 0
        opacity: bell.opacity
        anchors { left: bell.right; leftMargin: root.u(16); verticalCenter: bell.verticalCenter }
        spacing: root.u(8)
        Repeater {
            model: root.lock.notices
            Column {
                id: notice
                required property var modelData
                Say { text: notice.modelData.app; font.pixelSize: root.u(13); color: Appearance.colors.colPrimary; width: Math.min(implicitWidth, root.u(280)) }
                Say { text: notice.modelData.text; width: Math.min(implicitWidth, root.u(280)) }
            }
        }
    }

    // ---- the password, on the lower edge
    Part {
        id: ask
        visible: root.lock.here
        turn: 2
        width: root.u(420); height: root.u(66)
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(root.middle + root.reach * 0.8)
        StyledRectangularShadow { target: box }
        Field { id: box; lock: root.lock; unit: root.k }
    }
    Rectangle { // what else there is to say
        readonly property string text: root.lock.length > 0 && root.lock.message !== "" ? root.lock.message : root.lock.remote
        readonly property bool warns: root.lock.length > 0 && root.lock.message !== ""
        visible: text !== ""
        opacity: root.lock.rise(3) * (1 - root.lock.fall(3))
        anchors.horizontalCenter: parent.horizontalCenter
        y: ask.y - height - root.u(12)
        width: note.implicitWidth + root.u(32); height: root.u(36); radius: height / 2
        color: warns ? Appearance.colors.colErrorContainer : Appearance.colors.colTertiaryContainer
        Say { id: note; anchors.centerIn: parent; text: parent.text; font.pixelSize: root.u(15); color: parent.warns ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnTertiaryContainer }
    }

    // ---- loose pills along the bottom
    Row {
        visible: root.lock.here
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: root.u(26) }
        spacing: root.u(12)
        component Bit: Rectangle { height: root.u(64); radius: height / 2; color: Appearance.colors.colLayer1Base; opacity: root.lock.rise(3) * (1 - root.lock.fall(3)); transform: Translate { y: root.u(30) * (1 - root.lock.rise(3)) } }
        Bit {
            width: who.implicitWidth + root.u(30)
            Row {
                id: who
                x: root.u(8)
                anchors.verticalCenter: parent.verticalCenter
                spacing: root.u(12)
                Avatar { width: root.u(48); height: width }
                Say { anchors.verticalCenter: parent.verticalCenter; text: root.lock.user }
            }
        }
        Bit {
            id: song
            readonly property var media: root.lock.media
            visible: media !== null
            width: root.u(420)
            Art { id: cover; x: root.u(8); anchors.verticalCenter: parent.verticalCenter; width: root.u(48); height: width; source: song.media?.art ?? "" }
            Column {
                anchors { left: cover.right; leftMargin: root.u(12); right: keys.left; rightMargin: root.u(8); verticalCenter: parent.verticalCenter }
                Say { width: parent.width; text: song.media?.title ?? "" }
                Say { width: parent.width; visible: text !== ""; text: song.media?.artist ?? ""; font.pixelSize: root.u(13); color: Appearance.colors.colSubtext }
            }
            Row {
                id: keys
                anchors { right: parent.right; rightMargin: root.u(9); verticalCenter: parent.verticalCenter }
                spacing: root.u(4)
                Tap { side: root.u(44); symbol: "skip_previous"; name: Translation.tr("Previous"); enabled: song.media?.canPrevious ?? false; onPressed: root.lock.previousSong() }
                Tap { side: root.u(48); shape: song.media?.playing ? MaterialShape.Shape.Cookie9Sided : MaterialShape.Shape.Circle; on: true; symbol: song.media?.playing ? "pause" : "play_arrow"; name: song.media?.playing ? Translation.tr("Pause") : Translation.tr("Play"); onPressed: root.lock.toggleSong() }
                Tap { side: root.u(44); symbol: "skip_next"; name: Translation.tr("Next"); enabled: song.media?.canNext ?? false; onPressed: root.lock.nextSong() }
            }
        }
        Bit {
            width: facts.implicitWidth + root.u(34)
            Row {
                id: facts
                anchors { right: parent.right; rightMargin: root.u(9); verticalCenter: parent.verticalCenter }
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
}
