// From caelestia-dots/shell, modules/bar/popouts/AudioPopout.qml (GPL-3.0).
pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import QtQuick
import Quickshell.Services.Pipewire

Column {
    id: root
    width: Appearance.room(320)
    spacing: 4
    PwObjectTracker { objects: Audio.outputDevices.concat(Audio.inputDevices) }

    Heading { text: Translation.tr("Output device") }
    Devices { model: Audio.outputDevices; current: Audio.sink; onPicked: node => Audio.setDefaultSink(node) }
    Hint { visible: Audio.outputDevices.length === 0; text: Translation.tr("No output device") }
    Item { width: 1; height: 6 }
    Heading { text: Translation.tr("Input device") }
    Devices { model: Audio.inputDevices; current: Audio.source; onPicked: node => Audio.setDefaultSource(node) }
    Hint { visible: Audio.inputDevices.length === 0; text: Translation.tr("No microphone") }
    Item { width: 1; height: 6 }
    Heading {
        text: Audio.sink?.audio?.muted ?? false ? Translation.tr("Volume (muted)") : Translation.tr("Volume (%1%)").arg(Math.round(Audio.value * 100))
    }
    StyledSlider {
        Accessible.name: Translation.tr("Volume")
        width: parent.width
        enabled: Audio.ready
        configuration: StyledSlider.Configuration.M
        value: Audio.value
        onMoved: Audio.slide(Audio.sink?.audio, value)
    }

    component Heading: StyledText { font.pixelSize: Appearance.px(15); font.weight: Font.Medium; color: Appearance.m3colors.m3onSurface; bottomPadding: 4 }
    component Hint: StyledText { font.pixelSize: Appearance.px(13); color: Appearance.m3colors.m3onSurfaceVariant; bottomPadding: 4 }
    component Devices: Column {
        id: devices
        property alias model: repeater.model
        property var current: null
        signal picked(var node)
        width: parent.width
        Repeater {
            id: repeater
            Rectangle {
                id: row
                required property var modelData
                readonly property bool on: devices.current?.id === row.modelData.id
                width: devices.width; height: Appearance.room(32)
                radius: 10
                color: "transparent"
                HoverLayer { hovered: mouse.containsMouse; pressed: mouse.pressed }
                Rectangle { // radio
                    x: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18; height: 18; radius: 9
                    color: "transparent"
                    border.width: 2
                    border.color: row.on ? Appearance.m3colors.m3primary : Appearance.m3colors.m3onSurfaceVariant
                    Rectangle { anchors.centerIn: parent; width: 8; height: 8; radius: 4; color: Appearance.m3colors.m3primary; scale: row.on ? 1 : 0; Behavior on scale { Anim { type: Anim.FastSpatial } } }
                }
                StyledText {
                    anchors { left: parent.left; leftMargin: 34; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                    text: Audio.friendlyDeviceName(row.modelData)
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.px(14)
                    color: Appearance.m3colors.m3onSurface
                }
                MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: devices.picked(row.modelData) }
                Accessible.role: Accessible.RadioButton
                Accessible.name: Audio.friendlyDeviceName(row.modelData)
            }
        }
    }
}
