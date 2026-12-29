// Layout from caelestia-dots/shell, modules/dashboard/Dash.qml and modules/dashboard/dash (GPL-3.0).
pragma ComponentBehavior: Bound
import qs.services
import qs.services.core
import qs.services.dashboard
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.ii.background.widgets.kit
import QtQuick
import Quickshell.Io
import Quickshell.Widgets
import "../media"
import "."

Item {
    id: root
    implicitWidth: Appearance.room(842)
    implicitHeight: Appearance.room(404)
    ServiceRef { service: ResourceUsage; active: root.visible }
    property bool counted: false
    function count(): void {
        if (root.counted === root.visible) return;
        root.counted = root.visible;
        HomeServerData.addUser("server", root.visible ? 1 : -1);
        Weather.users += root.visible ? 1 : -1;
    }
    onVisibleChanged: root.count()
    Component.onCompleted: root.count()
    Component.onDestruction: if (root.counted) { HomeServerData.addUser("server", -1); Weather.users--; }

    Card { // weather
        width: Appearance.room(249); height: Appearance.room(122)
        Row {
            anchors.centerIn: parent
            spacing: Appearance.room(24)
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: Weather.hasData ? Weather.condition.icon : Weather.stateIcon; iconSize: Appearance.room(74); color: Appearance.m3colors.m3secondary }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Appearance.room(6)
                StyledText { anchors.horizontalCenter: parent.horizontalCenter; visible: Weather.hasData; text: Weather.data.temp || ""; font.pixelSize: Appearance.px(34); font.weight: Font.Medium; color: Appearance.m3colors.m3primary }
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(implicitWidth, Appearance.room(112))
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Weather.hasData ? Text.NoWrap : Text.WordWrap
                    elide: Text.ElideRight
                    maximumLineCount: 3
                    text: Weather.hasData ? Weather.conditionText : Weather.stateText
                    font.pixelSize: Appearance.px(15)
                    color: Appearance.m3colors.m3onSurface
                }
            }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Weather.hasData ? Dashboard.tab = "weather" : Weather.stateAction() }
    }
    Card { // who and where
        x: Appearance.room(261); width: Appearance.room(366); height: Appearance.room(122)
        ClippingRectangle {
            id: picture
            x: Appearance.room(14)
            anchors.verticalCenter: parent.verticalCenter
            width: Appearance.room(94); height: Appearance.room(94); radius: Appearance.room(47)
            color: Appearance.m3colors.m3surfaceContainerHighest
            MaterialSymbol { anchors.centerIn: parent; visible: face.status !== Image.Ready; text: "person"; fill: 1; iconSize: Appearance.room(48); color: Appearance.m3colors.m3onSurfaceVariant }
            Image { id: face; anchors.fill: parent; sourceSize: Qt.size(141, 141); fillMode: Image.PreserveAspectCrop; asynchronous: true }
            Process {
                running: true
                command: ["sh", "-c", 'for f in "$HOME/.face" "$HOME/.face.icon" "/var/lib/AccountsService/icons/$USER"; do [ -s "$f" ] && { printf %s "$f"; exit 0; }; done; exit 1']
                stdout: StdioCollector { id: found }
                onExited: code => { if (code === 0 && found.text) face.source = `file://${found.text}`; }
            }
        }
        Column {
            anchors { left: picture.right; leftMargin: Appearance.room(24); right: parent.right; rightMargin: Appearance.room(12); verticalCenter: parent.verticalCenter }
            spacing: Appearance.room(14)
            Fact { color: Appearance.m3colors.m3primary; text: SystemInfo.distroName; distro: true }
            Fact { color: Appearance.m3colors.m3secondary; text: "Hyprland"; symbol: "select_window" }
            Fact { color: Appearance.m3colors.m3tertiary; text: Translation.tr("up %1").arg(DateTime.uptime); symbol: "timer" }
        }
    }
    Card { // clock
        y: Appearance.room(134); width: Appearance.room(108); height: Appearance.room(270)
        Column {
            anchors.centerIn: parent
            spacing: Appearance.room(4)
            readonly property bool twelve: /ap/i.test(Config.options.time.format)
            Digits { value: parent.twelve ? DateTime.hours % 12 || 12 : DateTime.hours }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Appearance.room(6)
                Repeater { model: 3; Rectangle { width: Appearance.room(7); height: Appearance.room(7); radius: Appearance.room(3.5); color: Appearance.m3colors.m3primary } }
            }
            Digits { value: DateTime.minutes }
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                topPadding: Appearance.room(14)
                text: DateTime.calendarLocale.toString(DateTime.now, "ddd, d")
                font.pixelSize: Appearance.px(16)
                color: Appearance.m3colors.m3tertiary
            }
        }
    }
    Card { x: Appearance.room(120); y: Appearance.room(134); width: Appearance.room(378); height: Appearance.room(270); Calendar { anchors.fill: parent; anchors.margins: Appearance.room(12) } }
    Card { // processor, memory, disk
        x: Appearance.room(510); y: Appearance.room(134); width: Appearance.room(117); height: Appearance.room(270)
        Row {
            anchors.centerIn: parent
            spacing: Appearance.room(9)
            Meter { value: ResourceUsage.cpuReady ? ResourceUsage.cpuUsage : 0; symbol: "memory"; color: Appearance.m3colors.m3primary }
            Meter { value: ResourceUsage.ready ? ResourceUsage.memoryUsedPercentage : 0; symbol: "memory_alt"; color: Appearance.m3colors.m3secondary }
            Meter { value: HomeServerData.diskTotal > 0 ? HomeServerData.diskUsed / HomeServerData.diskTotal : 0; symbol: "hard_disk"; color: Appearance.m3colors.m3tertiary }
        }
    }
    Card { // music
        id: music
        x: Appearance.room(639); width: Appearance.room(203); height: Appearance.room(404)
        readonly property var player: MprisController.activePlayer
        Timer { running: root.visible && MprisController.isPlaying; interval: 1000; repeat: true; triggeredOnStart: true; onTriggered: music.player?.positionChanged() }
        Arc {
            anchors.centerIn: cover
            width: Appearance.room(166); height: Appearance.room(166)
            stroke: Appearance.room(6)
            from: -180
            sweep: 180
            value: (music.player?.length ?? 0) > 0 ? music.player.position / music.player.length : 0
        }
        Cover { id: cover; x: (parent.width - width) / 2; y: Appearance.room(48); width: Appearance.room(142); height: Appearance.room(142) }
        Column {
            anchors { left: parent.left; right: parent.right; margins: Appearance.room(14); top: cover.bottom; topMargin: Appearance.room(24) }
            spacing: Appearance.room(9)
            Words { text: music.player?.trackTitle || Translation.tr("Nothing playing"); font.pixelSize: Appearance.px(17); font.weight: Font.Medium; color: Appearance.m3colors.m3primary }
            Words { visible: text !== ""; text: music.player?.trackAlbum ?? ""; font.pixelSize: Appearance.px(14); color: Appearance.m3colors.m3outline }
            Words { visible: text !== ""; text: music.player?.trackArtist ?? ""; font.pixelSize: Appearance.px(15); color: Appearance.m3colors.m3secondary }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                topPadding: Appearance.room(8)
                spacing: Appearance.room(6)
                RoundButton { symbol: "skip_previous"; name: Translation.tr("Previous"); enabled: MprisController.canGoPrevious; onClicked: MprisController.previous() }
                RoundButton { symbol: MprisController.isPlaying ? "pause" : "play_arrow"; name: Translation.tr("Play or pause"); iconSize: Appearance.room(26); enabled: MprisController.canTogglePlaying; onClicked: MprisController.togglePlaying() }
                RoundButton { symbol: "skip_next"; name: Translation.tr("Next"); enabled: MprisController.canGoNext; onClicked: MprisController.next() }
            }
        }
    }

    component Digits: StyledText {
        property int value: 0
        anchors.horizontalCenter: parent.horizontalCenter
        text: String(value).padStart(2, "0")
        font.pixelSize: Appearance.px(37)
        font.weight: Font.DemiBold
        color: Appearance.m3colors.m3secondary
    }
    component Words: StyledText {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
    }
    component Fact: Row {
        id: fact
        property string text: ""
        property string symbol: ""
        property bool distro: false
        property color color
        width: parent.width
        spacing: Appearance.room(10)
        MaterialSymbol { width: Appearance.room(20); visible: !fact.distro; anchors.verticalCenter: parent.verticalCenter; text: fact.symbol; fill: 1; iconSize: Appearance.room(19); color: fact.color }
        CustomIcon { visible: fact.distro; anchors.verticalCenter: parent.verticalCenter; width: Appearance.room(20); height: Appearance.room(18); source: SystemInfo.distroIcon; colorize: true; color: fact.color }
        StyledText { anchors.verticalCenter: parent.verticalCenter; text: ":"; font.pixelSize: Appearance.px(16); color: Appearance.m3colors.m3onSurface }
        StyledText { anchors.verticalCenter: parent.verticalCenter; width: fact.width - Appearance.room(46); elide: Text.ElideRight; text: fact.text; font.pixelSize: Appearance.px(16); color: Appearance.m3colors.m3onSurface }
    }
    component Meter: Column {
        id: meter
        property real value: 0
        property string symbol: ""
        property color color
        spacing: Appearance.room(8)
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Appearance.room(10); height: Appearance.room(206); radius: Appearance.room(5)
            color: Appearance.m3colors.m3surfaceContainerHighest
            Rectangle {
                anchors.bottom: parent.bottom
                width: Appearance.room(10); radius: Appearance.room(5)
                height: Math.max(width, parent.height * Math.min(1, meter.value))
                color: meter.color
                Behavior on height { Anim { type: Anim.StandardLarge } }
            }
        }
        MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: meter.symbol; iconSize: Appearance.room(22); color: meter.color }
    }
}
