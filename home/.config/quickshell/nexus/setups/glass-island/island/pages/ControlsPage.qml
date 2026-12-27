import QtQuick
import qs.services
import "../.."

Page {
    id: root
    implicitHeight: grid.height + 96
    Controls { id: controls; screen: root.screen }
    Grid {
        id: grid
        columns: 2
        spacing: 8
        Repeater { model: controls.list.length; Tile { required property int index; look: root.look; control: controls.list[index]; width: (root.width - 8) / 2; implicitHeight: 48; radius: 14 } }
    }
    Slider {
        look: root.look
        y: grid.height + 12
        width: parent.width
        implicitHeight: 38
        symbol: controls.volumeIcon
        value: controls.muted ? 0 : controls.volume
        name: Translation.tr("Volume")
        onMoved: v => { if (controls.sound) { controls.sound.muted = false; controls.sound.volume = v; } }
        onPressedIcon: Audio.toggleMute()
    }
    Slider {
        look: root.look
        y: grid.height + 58
        width: parent.width
        implicitHeight: 38
        symbol: "light_mode"
        value: controls.monitor?.brightness ?? 0
        name: Translation.tr("Brightness")
        onMoved: v => controls.monitor?.setBrightness(v)
    }
}
