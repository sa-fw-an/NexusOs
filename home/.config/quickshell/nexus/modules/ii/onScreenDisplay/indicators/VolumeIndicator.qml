import qs.services
import QtQuick
import qs.modules.ii.onScreenDisplay

OsdValueIndicator {
    id: osdValues
    value: Audio.sink?.audio.volume ?? 0
    // the level in the glyph, as the island and the bar show it
    icon: (Audio.sink?.audio.muted ?? false) ? "volume_off" : value <= 0.001 ? "volume_mute" : value < 0.5 ? "volume_down" : "volume_up"
    name: Translation.tr("Volume")
    valueText: (Audio.sink?.audio.muted ?? false) ? Translation.tr("Muted") : Math.round(value * 100) + "%"
}
