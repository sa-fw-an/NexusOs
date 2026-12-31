// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/widgets/IrisControlsFace.qml).
import QtQuick
import qs.services
import ".."
import "../../shared"

Face {
    id: root
    padding: 14
    Controls { id: controls; screen: root.screen }
    Grid {
        id: grid
        columns: 2
        spacing: 8
        Repeater {
            model: root.large ? 6 : 4
            Tile { required property int index; look: root.look; control: controls.list[index]; width: (root.width - 2 * root.padding - 8) / 2; implicitHeight: root.large ? 58 : 42 }
        }
    }
    Slider {
        id: sound
        look: root.look
        width: parent.width
        y: root.large ? grid.height + 14 : parent.height - height
        implicitHeight: root.large ? 38 : 32
        symbol: controls.volumeIcon
        value: controls.muted ? 0 : controls.volume
        enabled: controls.sound !== null
        name: Translation.tr("Volume")
        onMoved: v => { Audio.setLevel(controls.sound, v); }
        onPressedIcon: Audio.toggleMute()
    }
    Slider {
        visible: root.large
        look: root.look
        width: parent.width
        y: sound.y + sound.height + 10
        implicitHeight: 38
        symbol: "light_mode"
        value: controls.monitor?.brightness ?? 0
        enabled: controls.monitor?.available ?? false
        name: Translation.tr("Brightness")
        onMoved: v => controls.monitor?.setBrightness(v)
    }
}
