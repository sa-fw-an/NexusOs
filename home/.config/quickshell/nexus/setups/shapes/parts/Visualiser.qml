import QtQuick
import Quickshell
import qs.services.media
import qs.modules.common
import "../faces"

// Bars along the bottom edge that follow the sound; a line of dots while it is quiet. Drawn again only when new levels come.
Item {
    id: root
    property bool live: true
    property real thick: 4
    property real pitch: 12
    property color low: Appearance.colors.colPrimaryContainer
    property color high: Appearance.colors.colPrimary
    property real base: 0 // > 0: the bars stand this high above the edge, with their reflection below and marks at their peaks
    readonly property bool sounding: root.live && AudioLevels.active
    property var levels: new Array(24).fill(0)
    property var peaks: new Array(24).fill(0)
    function four(l: var, i: int): vector4d { return Qt.vector4d(l[i], l[i + 1], l[i + 2], l[i + 3]); }
    function follow(bars: var): void {
        root.levels = root.levels.map((v, i) => { const to = bars[i] ?? 0; return v + (to - v) * (to > v ? 0.65 : 0.4); });
        if (root.base > 0) root.peaks = root.levels.map((v, i) => Math.max(v, root.peaks[i] - 0.012));
    }

    Uses { service: AudioLevels; key: "fullRateUsers"; active: root.sounding }
    Connections { target: AudioLevels; enabled: root.sounding; function onFrame() { root.follow(AudioLevels.bars); } }
    Timer { // the last bars sink when the music stops
        interval: 42
        repeat: true
        running: !root.sounding && (root.levels.some(v => v > 0) || root.peaks.some(v => v > 0))
        onTriggered: { root.follow([]); if (!root.live || Math.max(...root.levels, ...root.peaks) < 0.01) root.levels = root.peaks = new Array(24).fill(0); }
    }

    ShaderEffect {
        anchors.fill: parent
        property real thick: root.thick
        property real pitch: root.pitch
        property size size: Qt.size(width, height)
        property vector4d a0: root.four(root.levels, 0)
        property vector4d a1: root.four(root.levels, 4)
        property vector4d a2: root.four(root.levels, 8)
        property vector4d a3: root.four(root.levels, 12)
        property vector4d a4: root.four(root.levels, 16)
        property vector4d a5: root.four(root.levels, 20)
        property vector4d p0: root.four(root.peaks, 0)
        property vector4d p1: root.four(root.peaks, 4)
        property vector4d p2: root.four(root.peaks, 8)
        property vector4d p3: root.four(root.peaks, 12)
        property vector4d p4: root.four(root.peaks, 16)
        property vector4d p5: root.four(root.peaks, 20)
        property real base: root.base
        property color low: root.low
        property color high: root.high
        fragmentShader: `file://${Quickshell.shellPath("setups/shapes/parts/bars.frag.qsb")}`
    }
}
