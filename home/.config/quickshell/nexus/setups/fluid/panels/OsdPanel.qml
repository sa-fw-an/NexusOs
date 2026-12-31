// From caelestia-dots/shell, modules/osd (GPL-3.0).
pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.motion
import qs.modules.common.widgets
import QtQuick
import Quickshell
import "."

// Volume and brightness from the middle of the right edge; a short message (microphone, Caps Lock) takes their place.
Panel {
    id: root
    required property var frame
    required property ShellScreen screen
    readonly property var message: root.frame.message
    readonly property var brightness: Brightness.getMonitorForScreen(root.screen)
    readonly property bool hovered: hover.hovered

    implicitWidth: root.message ? note.implicitWidth + 24 : sliders.implicitWidth + 25
    implicitHeight: root.message ? note.implicitHeight + 30 : sliders.implicitHeight + 30
    width: implicitWidth * (1 - offset)
    height: implicitHeight
    clip: true
    onOpenChanged: if (root.open && !GlobalStates.osdVolumeOpen) root.frame.message = null // opened from the edge: the sliders
    Connections { // its time is over, but the pointer keeps the panel out
        target: GlobalStates
        function onOsdVolumeOpenChanged() { Qt.callLater(root.calm); }
    }
    function calm(): void { if (root.open && !GlobalStates.osdVolumeOpen) root.frame.message = null; }
    HoverHandler { id: hover; onHoveredChanged: hovered ? keep.start() : keep.stop() }
    Timer { id: keep; interval: 500; repeat: true; triggeredOnStart: true; onTriggered: if (GlobalStates.osdVolumeOpen) root.frame.keepOsd() }

    Row {
        id: sliders
        visible: !root.message
        x: 15
        y: 15
        spacing: 12
        FilledSlider {
            Accessible.name: Translation.tr("Volume")
            readonly property bool muted: Audio.sink?.audio?.muted ?? false
            symbol: muted ? "volume_off" : value <= 0 ? "volume_mute" : value < 0.5 ? "volume_down" : "volume_up"
            to: Audio.volumeCeiling
            value: Audio.value
            enabled: Audio.ready
            onMoved: Audio.setLevel(Audio.sink?.audio, value)
            Wheel { onTurned: up => up ? Audio.incrementVolume() : Audio.decrementVolume() }
        }
        FilledSlider {
            Accessible.name: Translation.tr("Brightness")
            visible: root.brightness?.available ?? false
            symbol: `brightness_${Math.round(value * 6) + 1}`
            value: root.brightness?.brightness ?? 0
            onMoved: root.brightness?.setBrightness(value)
            Wheel { onTurned: up => root.brightness?.setBrightness(root.brightness.brightness + (up ? 0.05 : -0.05)) }
        }
    }
    Column {
        id: note
        visible: !!root.message
        x: 14
        y: 15
        spacing: 6
        readonly property color ink: root.message?.error ? Appearance.m3colors.m3error : Appearance.m3colors.m3onSurface
        MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: root.message?.icon ?? ""; iconSize: 30; fill: 1; color: root.message?.error ? note.ink : Appearance.m3colors.m3primary }
        StyledText { width: Appearance.room(110); horizontalAlignment: Text.AlignHCenter; wrapMode: Text.WordWrap; text: root.message?.title ?? ""; font.pixelSize: Appearance.px(14); color: note.ink }
        StyledText { width: Appearance.room(110); visible: text !== ""; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight; text: root.message?.value ?? ""; font.pixelSize: Appearance.px(13); color: Appearance.m3colors.m3onSurfaceVariant }
    }
    component Wheel: MouseArea {
        id: wheelArea
        signal turned(bool up)
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: event => {
            const n = ScrollUtils.amounts(wheelArea, event, 50);
            for (let i = 0; i < Math.abs(n); i++) turned(n > 0);
        }
    }
}
