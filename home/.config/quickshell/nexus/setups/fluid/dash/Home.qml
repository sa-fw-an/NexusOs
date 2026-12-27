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
    implicitWidth: 842
    implicitHeight: 404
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
        width: 249; height: 122
        Row {
            anchors.centerIn: parent
            spacing: 24
            MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; text: Weather.hasData ? Weather.condition.icon : Weather.stateIcon; iconSize: 74; color: Appearance.m3colors.m3secondary }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                StyledText { anchors.horizontalCenter: parent.horizontalCenter; visible: Weather.hasData; text: Weather.data.temp || ""; font.pixelSize: 34; font.weight: Font.Medium; color: Appearance.m3colors.m3primary }
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(implicitWidth, 112)
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Weather.hasData ? Text.NoWrap : Text.WordWrap
                    elide: Text.ElideRight
                    maximumLineCount: 3
                    text: Weather.hasData ? Weather.conditionText : Weather.stateText
                    font.pixelSize: 15
                    color: Appearance.m3colors.m3onSurface
                }
            }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Weather.hasData ? Dashboard.tab = "weather" : Weather.stateAction() }
    }
    Card { // who and where
        x: 261; width: 366; height: 122
        ClippingRectangle {
            id: picture
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            width: 94; height: 94; radius: 47
            color: Appearance.m3colors.m3surfaceContainerHighest
            MaterialSymbol { anchors.centerIn: parent; visible: face.status !== Image.Ready; text: "person"; fill: 1; iconSize: 48; color: Appearance.m3colors.m3onSurfaceVariant }
            Image { id: face; anchors.fill: parent; sourceSize: Qt.size(141, 141); fillMode: Image.PreserveAspectCrop; asynchronous: true }
            Process {
                running: true
                command: ["sh", "-c", 'for f in "$HOME/.face" "$HOME/.face.icon" "/var/lib/AccountsService/icons/$USER"; do [ -s "$f" ] && { printf %s "$f"; exit 0; }; done; exit 1']
                stdout: StdioCollector { id: found }
                onExited: code => { if (code === 0 && found.text) face.source = `file://${found.text}`; }
            }
        }
        Column {
            anchors { left: picture.right; leftMargin: 24; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            spacing: 14
            Fact { color: Appearance.m3colors.m3primary; text: SystemInfo.distroName; distro: true }
            Fact { color: Appearance.m3colors.m3secondary; text: "Hyprland"; symbol: "select_window" }
            Fact { color: Appearance.m3colors.m3tertiary; text: Translation.tr("up %1").arg(DateTime.uptime); symbol: "timer" }
        }
    }
    Card { // clock
        y: 134; width: 108; height: 270
        Column {
            anchors.centerIn: parent
            spacing: 4
            readonly property bool twelve: /ap/i.test(Config.options.time.format)
            Digits { value: parent.twelve ? DateTime.hours % 12 || 12 : DateTime.hours }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 6
                Repeater { model: 3; Rectangle { width: 7; height: 7; radius: 3.5; color: Appearance.m3colors.m3primary } }
            }
            Digits { value: DateTime.minutes }
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                topPadding: 14
                text: DateTime.calendarLocale.toString(DateTime.now, "ddd, d")
                font.pixelSize: 16
                color: Appearance.m3colors.m3tertiary
            }
        }
    }
    Card { x: 120; y: 134; width: 378; height: 270; Calendar { anchors.fill: parent; anchors.margins: 12 } }
    Card { // processor, memory, disk
        x: 510; y: 134; width: 117; height: 270
        Row {
            anchors.centerIn: parent
            spacing: 9
            Meter { value: ResourceUsage.cpuReady ? ResourceUsage.cpuUsage : 0; symbol: "memory"; color: Appearance.m3colors.m3primary }
            Meter { value: ResourceUsage.ready ? ResourceUsage.memoryUsedPercentage : 0; symbol: "memory_alt"; color: Appearance.m3colors.m3secondary }
            Meter { value: HomeServerData.diskTotal > 0 ? HomeServerData.diskUsed / HomeServerData.diskTotal : 0; symbol: "hard_disk"; color: Appearance.m3colors.m3tertiary }
        }
    }
    Card { // music
        id: music
        x: 639; width: 203; height: 404
        readonly property var player: MprisController.activePlayer
        Timer { running: root.visible && MprisController.isPlaying; interval: 1000; repeat: true; triggeredOnStart: true; onTriggered: music.player?.positionChanged() }
        Arc {
            anchors.centerIn: cover
            width: 166; height: 166
            stroke: 6
            from: -180
            sweep: 180
            value: (music.player?.length ?? 0) > 0 ? music.player.position / music.player.length : 0
        }
        Cover { id: cover; x: (parent.width - width) / 2; y: 48; width: 142; height: 142 }
        Column {
            anchors { left: parent.left; right: parent.right; margins: 14; top: cover.bottom; topMargin: 24 }
            spacing: 9
            Words { text: music.player?.trackTitle || Translation.tr("Nothing playing"); font.pixelSize: 17; font.weight: Font.Medium; color: Appearance.m3colors.m3primary }
            Words { visible: text !== ""; text: music.player?.trackAlbum ?? ""; font.pixelSize: 14; color: Appearance.m3colors.m3outline }
            Words { visible: text !== ""; text: music.player?.trackArtist ?? ""; font.pixelSize: 15; color: Appearance.m3colors.m3secondary }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                topPadding: 8
                spacing: 6
                RoundButton { symbol: "skip_previous"; name: Translation.tr("Previous"); enabled: MprisController.canGoPrevious; onClicked: MprisController.previous() }
                RoundButton { symbol: MprisController.isPlaying ? "pause" : "play_arrow"; name: Translation.tr("Play or pause"); iconSize: 26; enabled: MprisController.canTogglePlaying; onClicked: MprisController.togglePlaying() }
                RoundButton { symbol: "skip_next"; name: Translation.tr("Next"); enabled: MprisController.canGoNext; onClicked: MprisController.next() }
            }
        }
    }

    component Digits: StyledText {
        property int value: 0
        anchors.horizontalCenter: parent.horizontalCenter
        text: String(value).padStart(2, "0")
        font.pixelSize: 37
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
        spacing: 10
        MaterialSymbol { width: 20; visible: !fact.distro; anchors.verticalCenter: parent.verticalCenter; text: fact.symbol; fill: 1; iconSize: 19; color: fact.color }
        CustomIcon { visible: fact.distro; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 18; source: SystemInfo.distroIcon; colorize: true; color: fact.color }
        StyledText { anchors.verticalCenter: parent.verticalCenter; text: ":"; font.pixelSize: 16; color: Appearance.m3colors.m3onSurface }
        StyledText { anchors.verticalCenter: parent.verticalCenter; width: fact.width - 46; elide: Text.ElideRight; text: fact.text; font.pixelSize: 16; color: Appearance.m3colors.m3onSurface }
    }
    component Meter: Column {
        id: meter
        property real value: 0
        property string symbol: ""
        property color color
        spacing: 8
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 10; height: 206; radius: 5
            color: Appearance.m3colors.m3surfaceContainerHighest
            Rectangle {
                anchors.bottom: parent.bottom
                width: 10; radius: 5
                height: Math.max(width, parent.height * Math.min(1, meter.value))
                color: meter.color
                Behavior on height { Anim { type: Anim.StandardLarge } }
            }
        }
        MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: meter.symbol; iconSize: 22; color: meter.color }
    }
}
