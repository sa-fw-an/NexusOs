// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/nihil/control/NihilControl.qml): switches, levels, and the lists behind them.
import QtQuick
import qs.services
import qs.services.core
import qs.services.dashboard
import qs.modules.common.widgets.states
import qs.modules.ii.bar.dashboard
import ".."
import "../../shared"

Item {
    id: root
    property bool live: false
    property var screen: null
    property string kind: ""
    readonly property real half: (width - 24) / 2
    function take() { if (Dashboard.pickerRequest !== "") { root.kind = Dashboard.pickerRequest === "bt" || Dashboard.pickerRequest === "bluetooth" ? "bt" : "wifi"; Dashboard.pickerRequest = ""; } }
    Component.onCompleted: take()
    Connections { target: Dashboard; function onPickerRequestChanged() { root.take(); } }
    Connections { target: Network; function onOffAskedChanged() { if (Network.offAsked) root.kind = "wifi"; } }
    ServiceRef { service: ResourceUsage; active: root.live }
    Controls { id: controls; screen: root.screen }

    component Level: Item {
        property string icon: ""
        property string title: ""
        property alias value: rail.value
        signal turned(real v)
        signal tap()
        width: root.half; height: 54
        Key { id: mark; anchors.verticalCenter: parent.verticalCenter; icon: parent.icon; name: parent.title; onPressed: parent.tap() }
        Words { x: 48; y: 5; text: parent.title; size: 13; color: Look.second }
        Words { anchors.right: parent.right; y: 5; text: `${Math.round(rail.value * 100)}%`; size: 12; figures: true; color: Look.third }
        Rail { id: rail; x: 48; y: 25; width: parent.width - x; enabled: parent.enabled; name: parent.title; onMoved: v => parent.turned(v) }
    }
    component Meter: Item {
        property string title: ""
        property string value: ""
        property real share: 0
        width: parent?.width ?? 0; height: 40
        Words { text: parent.title; size: 13; color: Look.second }
        Words { anchors.right: parent.right; text: parent.value; size: 13; figures: true }
        Rectangle { y: 26; width: parent.width; height: 4; radius: 2; color: Look.fillHover; Rectangle { height: 4; radius: 2; width: Math.max(4, parent.width * Math.min(1, parent.parent.share)); color: Look.ink } }
    }

    Column {
        width: root.half
        spacing: 14
        Head { title: Translation.tr("Control") }
        Grid {
            columns: 2
            spacing: 8
            Repeater {
                model: controls.list.length
                Rectangle {
                    id: tile
                    required property int index
                    readonly property var control: controls.list[index]
                    readonly property bool ready: control.ready ?? true
                    readonly property color tone: control.on && ready ? Look.overAccent : Look.ink
                    width: (root.half - 8) / 2; height: 62; radius: Look.card
                    color: control.on && ready ? Look.accent : area.containsMouse ? Look.fillHover : Look.fill
                    opacity: ready ? 1 : 0.5
                    Icon { x: 14; anchors.verticalCenter: parent.verticalCenter; text: tile.control.icon; size: 19; color: tile.tone }
                    Column {
                        x: 44
                        width: parent.width - x - 10
                        anchors.verticalCenter: parent.verticalCenter
                        Words { width: parent.width; text: tile.control.name; size: 13; font.weight: Font.DemiBold; color: tile.tone }
                        Words { width: parent.width; text: tile.ready ? tile.control.state : Translation.tr("Unavailable"); size: 12; color: Qt.alpha(tile.tone, 0.8) }
                    }
                    MouseArea {
                        id: area
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: tile.ready
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => { if (mouse.button === Qt.LeftButton) tile.control.go(); else if (tile.index < 2) root.kind = tile.index === 0 ? "wifi" : "bt"; }
                    }
                    FocusRing { show: tile.activeFocus }
                    activeFocusOnTab: ready
                    Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { control.go(); event.accepted = true; } }
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: tile.control.name
                    Accessible.checked: tile.control.on
                    Accessible.onPressAction: tile.control.go()
                }
            }
        }
        Column {
            width: parent.width
            Level { title: Translation.tr("Volume"); icon: controls.volumeIcon; value: controls.muted ? 0 : controls.volume; enabled: controls.sound !== null; onTurned: v => { Audio.setLevel(controls.sound, v); } onTap: Audio.toggleMute() }
            Level { title: Translation.tr("Microphone"); readonly property var mic: Audio.mic; icon: mic?.muted ?? true ? "mic_off" : "mic"; value: mic?.muted ?? true ? 0 : mic.volume; enabled: mic !== null; onTurned: v => { Audio.setLevel(mic, v); } onTap: Audio.toggleMicMute() }
            Level { title: Translation.tr("Brightness"); icon: "sun"; value: controls.monitor?.brightness ?? 0; enabled: controls.monitor?.available ?? false; onTurned: v => controls.monitor?.setBrightness(v) }
        }
    }

    Item {
        x: root.half + 24
        width: root.half
        height: parent.height
        Column {
            visible: root.kind === ""
            width: parent.width
            spacing: 14
            Head { title: Translation.tr("This computer"); Key { bare: true; icon: "wifi"; iconSize: 17; name: Translation.tr("Wi-Fi networks"); onPressed: root.kind = "wifi" } Key { bare: true; icon: "bluetooth"; iconSize: 17; name: Translation.tr("Bluetooth devices"); onPressed: root.kind = "bt" } }
            Rectangle {
                width: parent.width; height: 188; radius: Look.card
                color: Look.fill
                Column {
                    x: 18; y: 20
                    width: parent.width - 36
                    spacing: 14
                    Meter { title: Translation.tr("Processor"); value: ResourceUsage.cpuText; share: ResourceUsage.cpuUsage }
                    Meter { title: Translation.tr("Memory"); value: ResourceUsage.memoryText; share: ResourceUsage.memoryUsedPercentage }
                    Meter { title: Translation.tr("Swap"); value: ResourceUsage.ready ? `${Math.round(ResourceUsage.swapUsedPercentage * 100)}%` : "--"; share: ResourceUsage.swapUsedPercentage }
                }
            }
            Rectangle {
                visible: Battery.available
                width: parent.width; height: 82; radius: Look.card
                color: Look.fill
                Column {
                    x: 18; y: 18
                    width: parent.width - 36
                    Meter { title: Battery.isCharging ? Translation.tr("Charging") : Battery.onAc ? Translation.tr("Plugged in") : Translation.tr("On battery"); value: `${Math.round(Battery.percentage * 100)}%`; share: Battery.percentage }
                }
            }
        }
        Loader {
            anchors.fill: parent
            active: root.kind !== ""
            sourceComponent: DashPicker { kind: root.kind; color: "transparent"; onClosed: root.kind = "" }
        }
    }
}
