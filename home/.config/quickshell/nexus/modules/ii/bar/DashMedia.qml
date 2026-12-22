pragma ComponentBehavior: Bound
import qs.services
import qs.services.media
import qs.services.dashboard
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.bar.dashboard
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Pipewire

// Media tab: the island's card (same component) + a small mixer: every app playing sound and the outputs.
Item {
    id: root
    PwObjectTracker { objects: Audio.outputAppNodes.concat(Audio.outputDevices).concat(Audio.inputDevices) }

    RowLayout {
        anchors.fill: parent
        spacing: Appearance.spacing.m

        ColumnLayout { // left: the card, then the apps playing in the space under it
            Layout.preferredWidth: 452
            Layout.maximumWidth: 452 // its fill-width child must not widen the column over the Output card
            Layout.fillWidth: false
            Layout.fillHeight: true
            spacing: Appearance.spacing.m
            Rectangle { // the card, on its own art-tinted surface
                Layout.preferredWidth: 452
                Layout.preferredHeight: media.implicitHeight
                radius: Appearance.rounding.card
                color: media.colCard
                border.width: 1
                border.color: Appearance.colors.colCardBorder
                MediaCardContent {
                    id: media
                    anchors.fill: parent
                    live: Dashboard.open
                    showOutputPicker: false // one output list, the Output card on the right
                }
            }
            DashCard {
                order: 1
                Layout.fillWidth: true
                Layout.fillHeight: true // fills the space under the card (was ~55 % empty)
                title: Translation.tr("Apps playing")
                StyledText {
                    anchors.centerIn: parent
                    visible: Audio.outputAppNodes.length === 0
                    text: Translation.tr("No app is making sound")
                    color: Appearance.colors.colOnSurfaceVariant
                    font.pixelSize: Appearance.font.pixelSize.smallie
                }
                ListView {
                    anchors.fill: parent
                    clip: true
                    spacing: Appearance.spacing.s
                    model: Audio.outputAppNodes
                    delegate: ColumnLayout {
                        id: appRow
                        required property var modelData
                        width: ListView.view.width
                        spacing: Appearance.spacing.xs
                        RowLayout {
                            Layout.fillWidth: true
                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: Audio.appNodeDisplayName(appRow.modelData)
                                color: Appearance.colors.colOnSurface
                                font.pixelSize: Appearance.font.pixelSize.smallie
                            }
                            MaterialSymbol { // (GNOME Settings › Sound, pavucontrol): mute one app
                                id: muteBtn
                                readonly property bool muted: appRow.modelData.audio?.muted ?? false
                                text: muted ? "volume_off" : "volume_up"
                                iconSize: 16
                                color: muted ? Appearance.colors.colError : Appearance.colors.colOnSurfaceVariant
                                MouseArea {
                                    id: muteMouse
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: if (appRow.modelData.audio) appRow.modelData.audio.muted = !muteBtn.muted
                                }
                                PopupToolTip { extraVisibleCondition: muteMouse.containsMouse; text: muteBtn.muted ? Translation.tr("Unmute") : Translation.tr("Mute") }
                            }
                            StyledText {
                                text: `${Math.round((appRow.modelData.audio?.volume ?? 0) * 100)}%`
                                color: Appearance.colors.colOnSurfaceVariant
                                font.family: Appearance.font.family.numbers
                                font.pixelSize: Appearance.font.pixelSize.smaller
                            }
                        }
                        Rectangle { // per-app volume
                            id: bar
                            Layout.fillWidth: true
                            implicitHeight: 8
                            radius: 4
                            color: Appearance.colors.colSecondaryContainer
                            Rectangle {
                                height: parent.height
                                radius: 4
                                width: Math.max(8, parent.width * Math.min(1, appRow.modelData.audio?.volume ?? 0))
                                color: Appearance.colors.colPrimary
                            }
                            MouseArea {
                                anchors.fill: parent
                                anchors.topMargin: -6
                                anchors.bottomMargin: -6
                                cursorShape: Qt.PointingHandCursor
                                function setAt(x) { if (appRow.modelData.audio) appRow.modelData.audio.volume = Math.max(0, Math.min(1, x / bar.width)); }
                                onPressed: ev => setAt(ev.x)
                                onPositionChanged: ev => { if (pressed) setAt(ev.x); }
                                // the wheel nudges it 5 % a notch, like the bar's volume
                                property real wheelAcc: 0 // per 120 notch, so a touchpad doesn't jump (DashVSlider)
                                onWheel: ev => {
                                    const a = appRow.modelData.audio;
                                    if (!a) return;
                                    wheelAcc += ev.angleDelta.y;
                                    const steps = Math.trunc(wheelAcc / 120);
                                    if (steps === 0) return;
                                    wheelAcc -= steps * 120;
                                    a.volume = Math.max(0, Math.min(1, a.volume + 0.05 * steps));
                                }
                            }
                        }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Appearance.spacing.m
            // (GNOME Quick Settings / macOS Control Center Sound): outputs AND inputs; every device is
            // listed (the list scrolls; it used to stop silently at four)
            Repeater {
                model: [
                    { title: Translation.tr("Output"), sink: true, order: 2 },
                    { title: Translation.tr("Input"), sink: false, order: 3 },
                ]
                DashCard {
                    id: devCard
                    required property var modelData
                    readonly property var devices: devCard.modelData.sink ? Audio.outputDevices : Audio.inputDevices
                    order: devCard.modelData.order
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    title: devCard.modelData.title
                    StyledText {
                        anchors.centerIn: parent
                        visible: devCard.devices.length === 0
                        text: devCard.modelData.sink ? Translation.tr("No output device") : Translation.tr("No microphone")
                        color: Appearance.colors.colOnSurfaceVariant
                        font.pixelSize: Appearance.font.pixelSize.smallie
                    }
                    ListView {
                        anchors.fill: parent
                        clip: true
                        spacing: Appearance.spacing.xs
                        boundsBehavior: Flickable.StopAtBounds
                        model: devCard.devices
                        delegate: Rectangle {
                            id: dev
                            required property var modelData
                            readonly property bool current: (devCard.modelData.sink ? Audio.sink : Audio.source) === dev.modelData
                            width: ListView.view.width
                            height: Appearance.sizes.fieldHeight
                            radius: Appearance.rounding.verysmall
                            color: dev.current ? Appearance.colors.colSecondaryContainer : devMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Appearance.spacing.m
                                anchors.rightMargin: Appearance.spacing.m
                                spacing: Appearance.spacing.s
                                MaterialSymbol { text: dev.current ? "check" : devCard.modelData.sink ? "speaker" : "mic"; iconSize: 18; color: dev.current ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurfaceVariant }
                                StyledText {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: devCard.modelData.sink ? media.deviceName(dev.modelData) : Audio.friendlyDeviceName(dev.modelData)
                                    color: dev.current ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurface
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                }
                            }
                            MouseArea {
                                id: devMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: devCard.modelData.sink ? Audio.setDefaultSink(dev.modelData) : Audio.setDefaultSource(dev.modelData)
                            }
                        }
                    }
                }
            }
        }
    }
}
