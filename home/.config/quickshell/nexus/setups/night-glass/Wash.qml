// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/nihil/style/NWash.qml): light that is whole at its near end and gone by the far one.
import QtQuick

Rectangle {
    id: root
    property color tone: Look.fillHover
    radius: Math.min(height / 2, Look.small)
    function share(v) { return Qt.alpha(tone, tone.a * v); }
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: root.tone }
        GradientStop { position: 0.5; color: root.share(0.48) }
        GradientStop { position: 1; color: root.share(0) }
    }
}
