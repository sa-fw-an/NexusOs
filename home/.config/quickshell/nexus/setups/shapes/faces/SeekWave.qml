import QtQuick
import qs.modules.common

// How far the song is, as a wave. The wave is drawn once and slides along; a drag or a click seeks.
Item {
    id: root
    property color color: Appearance.colors.colPrimary
    property real value: 0        // 0..1
    property bool moving: false
    property bool canSeek: true
    signal seek(real to)

    readonly property real wavelength: 28
    readonly property real shown: area.pressed ? area.at : Math.max(0, Math.min(1, root.value))
    readonly property real head: Math.round(root.shown * width)
    implicitHeight: 24

    Item {
        clip: true
        width: Math.max(0, root.head - 5)
        height: parent.height
        Canvas {
            id: wave
            property real phase: 0
            x: -phase
            width: root.width + root.wavelength
            height: parent.height
            property color ink: root.color
            onInkChanged: requestPaint()
            onPaint: {
                const c = getContext("2d");
                c.clearRect(0, 0, width, height);
                c.strokeStyle = ink;
                c.lineWidth = 4;
                c.lineCap = "round";
                c.beginPath();
                for (let x = 0; x <= width; x += 2)
                    c.lineTo(x, height / 2 + 2.5 * Math.sin(x / root.wavelength * 2 * Math.PI));
                c.stroke();
            }
        }
        Timer { interval: 66; repeat: true; running: root.moving && !Appearance.reduceMotion; onTriggered: wave.phase = (wave.phase + 1) % root.wavelength }
    }
    Rectangle { x: Math.max(0, Math.min(root.width - width, root.head - 1.5)); anchors.verticalCenter: parent.verticalCenter; width: 3; height: root.height; radius: 1.5; color: root.color }
    Rectangle {
        x: Math.min(root.width, root.head + 6)
        width: Math.max(0, root.width - x)
        height: 4
        radius: 2
        anchors.verticalCenter: parent.verticalCenter
        color: Qt.alpha(root.color, 0.28)
        Rectangle { visible: parent.width > 12; anchors.right: parent.right; width: 4; height: 4; radius: 2; color: root.color }
    }
    MouseArea {
        id: area
        property real at: 0
        anchors.fill: parent
        enabled: root.canSeek
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        function follow(x: real): void { at = Math.max(0, Math.min(1, x / width)); }
        onPressed: mouse => follow(mouse.x)
        onPositionChanged: mouse => { if (pressed) follow(mouse.x); }
        onReleased: root.seek(at)
    }
}
