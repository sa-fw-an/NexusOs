import qs
import qs.services
import qs.services.island
import qs.services.lockkeys
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: root
    property string protectionMessage: ""
    readonly property bool low: Config.options.bar.bottom && !Config.options.bar.vertical // at a side "bottom" means right
    property var focusedScreen: ActiveScreen.screen // the screen the user is on (incl. Remote Desktop), null-safe

    property string currentIndicator: "volume"
    property var indicators: [
        {
            id: "volume",
            sourceUrl: "indicators/VolumeIndicator.qml"
        },
        {
            id: "brightness",
            sourceUrl: "indicators/BrightnessIndicator.qml"
        },
        {
            id: "gamma",
            sourceUrl: "indicators/GammaIndicator.qml"
        },
    ]

    // ---- microphone mute, Caps / Num Lock and keyboard layout had feedback only in
    // the bar's Dynamic Island, so nothing showed with the bar hidden or vertical. Same events as the island
    // (DynamicIsland.qml), shown here as a text OSD whenever the island does not own the OSD
    // (caelestia modules/osd microphone OSD, noctalia Modules/OSD LockKey type).
    property string msgIcon: ""
    property string msgTitle: ""
    property string msgValue: ""
    property int msgTime: 0 // ms, 0 = as long as the sliders
    property bool msgArmed: false // quiet start: no OSD for the state services report while (re)loading
    Timer { running: true; interval: 3000; onTriggered: root.msgArmed = true }
    function showMessage(icon, title, value, time = 0) {
        if (!root.msgArmed || DynamicIsland.ownsOsd) return;
        root.msgIcon = icon; root.msgTitle = title; root.msgValue = value; root.msgTime = time;
        root.protectionMessage = "";
        root.currentIndicator = "message";
        GlobalStates.osdVolumeOpen = true;
        osdTimeout.restart();
    }
    Connections {
        target: Audio.mic
        function onMutedChanged() {
            const m = Audio.mic?.muted ?? false;
            root.showMessage(m ? "mic_off" : "mic", Translation.tr("Microphone"), m ? Translation.tr("Muted") : Translation.tr("On"));
        }
    }
    Connections {
        target: DynamicIsland
        function onPlain(ev) { root.showMessage(ev.icon, ev.title, ev.subtitle, ev.duration); }
    }
    Connections {
        target: LockKeys
        function onLockKeyChanged(kind, on) {
            const caps = kind === "capslock";
            root.showMessage(caps ? "keyboard_capslock" : "dialpad", caps ? Translation.tr("Caps Lock") : Translation.tr("Num Lock"),
                on ? Translation.tr("On") : Translation.tr("Off"));
        }
    }
    Connections {
        target: HyprlandXkb
        function onCurrentLayoutNameChanged() {
            if (HyprlandXkb.layoutCodes.length <= 1 || !HyprlandXkb.currentLayoutName) return;
            root.showMessage("keyboard", Translation.tr("Keyboard layout"), HyprlandXkb.currentLayoutName);
        }
    }

    function triggerOsd() {
        // volume / brightness show in the bar's Dynamic Island while the bar is up
        if (DynamicIsland.ownsOsd && root.currentIndicator !== "gamma" && root.protectionMessage === "") return;
        GlobalStates.osdVolumeOpen = true;
        osdTimeout.restart();
    }

    Timer {
        id: osdTimeout
        interval: root.currentIndicator === "message" && root.msgTime > 0 ? root.msgTime : Config.options.osd.timeout
        repeat: false
        running: false
        onTriggered: {
            GlobalStates.osdVolumeOpen = false;
            root.protectionMessage = "";
        }
    }

    Connections {
        target: Brightness
        function onBrightnessChanged() {
            root.protectionMessage = "";
            root.currentIndicator = "brightness";
            root.triggerOsd();
        }
    }

    Connections {
        target: Hyprsunset
        function onGammaChangeAttempt() {
            root.protectionMessage = "";
            root.currentIndicator = "gamma";
            root.triggerOsd();
        }
    }

    Connections {
        // Listen to volume changes
        target: Audio.sink?.audio ?? null
        function onVolumeChanged() {
            if (!Audio.ready)
                return;
            root.currentIndicator = "volume";
            root.triggerOsd();
        }
        function onMutedChanged() {
            if (!Audio.ready)
                return;
            root.currentIndicator = "volume";
            root.triggerOsd();
        }
    }

    Connections {
        // Listen to protection triggers
        target: Audio
        function onSinkProtectionTriggered(reason) {
            root.protectionMessage = reason;
            root.currentIndicator = "volume";
            root.triggerOsd();
        }
    }

    // Slide motion (port of the caelestia-dots/shell OSD/drawer offset pattern, modules/osd/Wrapper.qml):
    // the window stays mapped until the slide-out has finished, then unloads (costs nothing while hidden).
    property bool osdMapped: false
    Connections {
        target: GlobalStates
        function onOsdVolumeOpenChanged() {
            if (GlobalStates.osdVolumeOpen) root.osdMapped = true;
            else if (!osdLoader.item) root.osdMapped = false;
        }
    }
    Timer { // safety net: never keep a hidden OSD window around
        running: root.osdMapped && !GlobalStates.osdVolumeOpen
        interval: 1000
        onTriggered: root.osdMapped = false
    }

    Loader {
        id: osdLoader
        active: root.osdMapped

        sourceComponent: PanelWindow {
            id: osdRoot
            color: "transparent"
            screen: root.focusedScreen

            WlrLayershell.namespace: "quickshell:onScreenDisplay"
            WlrLayershell.layer: WlrLayer.Overlay
            anchors {
                top: !root.low
                bottom: root.low
            }
            mask: Region {
                item: osdValuesWrapper
            }

            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            margins {
                top: Appearance.sizes.barHeight
                bottom: Appearance.sizes.barHeight
            }

            implicitWidth: columnLayout.implicitWidth
            implicitHeight: columnLayout.implicitHeight
            visible: osdLoader.active

            ColumnLayout {
                id: columnLayout
                anchors.horizontalCenter: parent.horizontalCenter

                Item {
                    id: osdValuesWrapper
                    // Extra space for shadow
                    implicitHeight: contentColumnLayout.implicitHeight
                    implicitWidth: contentColumnLayout.implicitWidth
                    clip: true

                    // 0 = tucked under the bar edge, 1 = shown; slides out of the bar like a drawer
                    property real reveal: 0
                    Component.onCompleted: if (GlobalStates.osdVolumeOpen) osdIn.restart()
                    Anim { id: osdIn; target: osdValuesWrapper; property: "reveal"; to: 1; type: Anim.EmphasizedDecel }
                    Anim {
                        id: osdOut
                        target: osdValuesWrapper; property: "reveal"; to: 0; type: Anim.EmphasizedAccel
                        onFinished: if (!GlobalStates.osdVolumeOpen) root.osdMapped = false
                    }
                    Connections {
                        target: GlobalStates
                        function onOsdVolumeOpenChanged() {
                            if (GlobalStates.osdVolumeOpen) { osdOut.stop(); osdIn.restart(); }
                            else { osdIn.stop(); osdOut.restart(); }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: GlobalStates.osdVolumeOpen = false
                    }

                    Column {
                        id: contentColumnLayout
                        anchors {
                            left: parent.left
                            right: parent.right
                        }
                        y: (root.low ? 1 : -1) * (1 - osdValuesWrapper.reveal) * (height + 8)
                        opacity: Math.min(1, osdValuesWrapper.reveal * 1.6)
                        spacing: 0

                        Loader {
                            id: osdIndicatorLoader
                            active: root.currentIndicator !== "message"
                            source: root.indicators.find(i => i.id === root.currentIndicator)?.sourceUrl ?? ""
                        }
                        Loader { // text OSD (mic, Caps / Num Lock, layout), the value indicator's box without a bar
                            active: root.currentIndicator === "message"
                            sourceComponent: Item {
                                // wider for "Downloaded" with the name of a file, up to twice and a half
                                readonly property real need: msgIconItem.width + msgTitleText.implicitWidth + msgValueText.implicitWidth + 2 * Appearance.spacing.m + Appearance.spacing.s + Appearance.spacing.l
                                implicitWidth: Math.max(Appearance.sizes.osdWidth, Math.min(2.5 * Appearance.sizes.osdWidth, Math.ceil(need) + 2)) + 2 * Appearance.sizes.elevationMargin
                                implicitHeight: msgBox.implicitHeight + 2 * Appearance.sizes.elevationMargin
                                StyledRectangularShadow { target: msgBox }
                                Rectangle {
                                    id: msgBox
                                    anchors { fill: parent; margins: Appearance.sizes.elevationMargin }
                                    radius: Appearance.rounding.windowRounding
                                    color: Appearance.colors.colLayer0
                                    border.width: 1
                                    border.color: Appearance.colors.colCardBorder
                                    implicitHeight: 48
                                    MaterialSymbol {
                                        id: msgIconItem
                                        anchors.left: parent.left; anchors.leftMargin: Appearance.spacing.m
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: root.msgIcon
                                        iconSize: 24
                                        color: Appearance.colors.colOnLayer0
                                    }
                                    StyledText {
                                        id: msgTitleText
                                        anchors.left: msgIconItem.right; anchors.leftMargin: Appearance.spacing.m
                                        anchors.right: msgValueText.left; anchors.rightMargin: Appearance.spacing.s
                                        anchors.verticalCenter: parent.verticalCenter
                                        elide: Text.ElideRight
                                        text: root.msgTitle
                                        font.pixelSize: Appearance.font.pixelSize.small
                                        color: Appearance.colors.colOnLayer0
                                    }
                                    StyledText {
                                        id: msgValueText
                                        anchors.right: parent.right; anchors.rightMargin: Appearance.spacing.l
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.min(implicitWidth, Math.max(parent.width * 0.55, parent.width - (parent.parent.need - implicitWidth)))
                                        elide: Text.ElideRight
                                        text: root.msgValue
                                        font.pixelSize: Appearance.font.pixelSize.small
                                        color: Appearance.colors.colOnLayer0
                                    }
                                }
                            }
                        }

                        Item {
                            id: protectionMessageWrapper
                            anchors.horizontalCenter: parent.horizontalCenter
                            implicitHeight: protectionMessageBackground.implicitHeight
                            implicitWidth: protectionMessageBackground.implicitWidth
                            opacity: root.protectionMessage !== "" ? 1 : 0

                            StyledRectangularShadow {
                                target: protectionMessageBackground
                            }
                            Rectangle {
                                id: protectionMessageBackground
                                anchors.centerIn: parent
                                color: Appearance.m3colors.m3error
                                property real padding: Appearance.spacing.s
                                implicitHeight: protectionMessageRowLayout.implicitHeight + padding * 2
                                implicitWidth: protectionMessageRowLayout.implicitWidth + padding * 2
                                radius: Appearance.rounding.normal

                                RowLayout {
                                    id: protectionMessageRowLayout
                                    anchors.centerIn: parent
                                    MaterialSymbol {
                                        id: protectionMessageIcon
                                        text: "dangerous"
                                        iconSize: Appearance.font.pixelSize.gigantic
                                        color: Appearance.m3colors.m3onError
                                    }
                                    StyledText {
                                        id: protectionMessageTextWidget
                                        horizontalAlignment: Text.AlignHCenter
                                        color: Appearance.m3colors.m3onError
                                        wrapMode: Text.Wrap
                                        text: root.protectionMessage
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "osdVolume"

        // while the island owns the OSD, trigger / toggle show the island's volume capsule
        // (the old OSD pill only appears when the island cannot show it, e.g. vertical bar / locked)
        function trigger() {
            if (DynamicIsland.ownsOsd) DynamicIsland.volumeEvent();
            else { root.currentIndicator = "volume"; root.triggerOsd(); }
        }

        function hide() {
            GlobalStates.osdVolumeOpen = false;
        }

        function toggle() {
            if (DynamicIsland.ownsOsd) DynamicIsland.volumeEvent();
            else if (GlobalStates.osdVolumeOpen) GlobalStates.osdVolumeOpen = false;
            else trigger();
        }
    }
    GlobalShortcut {
        name: "osdVolumeTrigger"
        description: "Triggers volume OSD on press"

        onPressed: {
            root.currentIndicator = "volume";
            root.triggerOsd();
        }
    }
    GlobalShortcut {
        name: "osdVolumeHide"
        description: "Hides volume OSD on press"

        onPressed: {
            GlobalStates.osdVolumeOpen = false;
        }
    }
}
