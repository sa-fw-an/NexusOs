pragma ComponentBehavior: Bound
import qs.services
import qs.services.dashboard
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import qs.modules.common.widgets.surface
import qs.modules.ii.bar.dashboard
import qs.modules.ii.bar.dashboard.media
import qs.modules.ii.bar.dashboard.listen
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Pipewire

// Media tab: the island's card (same component), what was played lately, the outputs and inputs, and a small mixer: every
// app playing sound, or the players to start while nothing plays.
Item {
    id: root
    PwObjectTracker { objects: root.visible ? Audio.outputAppNodes.concat(Audio.outputDevices).concat(Audio.inputDevices) : [] }

    RowLayout {
        anchors.fill: parent
        spacing: Appearance.spacing.m

        ColumnLayout { // left: the card, then the apps playing in the space under it
            Layout.preferredWidth: Appearance.room(452)
            Layout.maximumWidth: Appearance.room(452) // its fill-width child must not widen the column over the Output card
            Layout.fillWidth: false
            Layout.fillHeight: true
            spacing: Appearance.spacing.m
            Rectangle { // the card, on its own art-tinted surface
                Layout.preferredWidth: Appearance.room(452)
                Layout.preferredHeight: media.implicitHeight
                radius: Appearance.rounding.card
                color: media.colCard
                border.width: 1
                border.color: Appearance.colors.colCardBorder
                MediaCardContent {
                    id: media
                    anchors.fill: parent
                    live: Dashboard.open && root.visible
                    showStart: false
                    showOutputPicker: false // one output list, the Output card on the right
                }
            }
            RecentlyPlayed { order: 1; Layout.fillWidth: true; Layout.fillHeight: true }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Appearance.spacing.m
            // GNOME Quick Settings / macOS Control Center Sound: outputs AND inputs; every device is
            // listed (the list scrolls)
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
                    Layout.preferredHeight: devCard.contentTop + devCard.pad + Math.max(1, Math.min(4, devCard.devices.length)) * (Appearance.sizes.fieldHeight + Appearance.spacing.xs)
                        + (devVolume.visible ? devVolume.height + Appearance.spacing.xs : 0) // as high as its rows; more than 4 scroll
                    title: devCard.modelData.title
                    StyledText {
                        anchors.centerIn: parent
                        visible: devCard.devices.length === 0
                        text: devCard.modelData.sink ? Translation.tr("No output device") : Translation.tr("No microphone")
                        color: Appearance.colors.colOnSurfaceVariant
                        font.pixelSize: Appearance.font.pixelSize.smallie
                    }
                    RowLayout { // the volume of the device in use (GNOME Settings Sound, DankMaterialShell AudioTab)
                        id: devVolume
                        readonly property var audio: devCard.modelData.sink ? Audio.sink?.audio ?? null : Audio.mic
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        height: 28
                        visible: devCard.devices.length > 0 && devVolume.audio !== null
                        spacing: Appearance.spacing.s
                        HeaderIconButton {
                            implicitWidth: 28; implicitHeight: 28; iconSize: 18
                            readonly property bool muted: devVolume.audio?.muted ?? false
                            icon: devCard.modelData.sink ? (muted ? "volume_off" : "volume_up") : (muted ? "mic_off" : "mic")
                            iconColor: muted ? Appearance.colors.colError : Appearance.colors.colOnSurfaceVariant
                            tooltip: muted ? Translation.tr("Unmute") : Translation.tr("Mute")
                            onClicked: if (devVolume.audio) devVolume.audio.muted = !muted
                        }
                        VolumeBar { Layout.fillWidth: true; audio: devVolume.audio; label: `${devCard.modelData.title}, ${Translation.tr("Volume")}` }
                        StyledText {
                            Layout.preferredWidth: Appearance.room(40)
                            horizontalAlignment: Text.AlignRight
                            text: `${Math.round((devVolume.audio?.volume ?? 0) * 100)}%`
                            color: Appearance.colors.colOnSurfaceVariant
                            font.family: Appearance.font.family.numbers
                            font.pixelSize: Appearance.font.pixelSize.smaller
                        }
                    }
                    ListView {
                        anchors.fill: parent
                        anchors.bottomMargin: devVolume.visible ? devVolume.height + Appearance.spacing.s : 0
                        clip: true
                        spacing: Appearance.spacing.xs
                        boundsBehavior: Flickable.StopAtBounds
                        model: devCard.devices
                        delegate: Rectangle {
                            id: dev
                            required property var modelData
                            readonly property bool current: (devCard.modelData.sink ? Audio.sink : Audio.source) === dev.modelData
                            activeFocusOnTab: true
                            Accessible.role: Accessible.RadioButton
                            Accessible.name: devName.text
                            Accessible.checked: dev.current
                            Accessible.onPressAction: dev.act()
                            Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { dev.act(); event.accepted = true; } }
                            FocusRing { show: dev.activeFocus; offset: 0 } // the list cuts what sticks out
                            onActiveFocusChanged: if (dev.activeFocus) dev.ListView.view.currentIndex = dev.ListView.view.indexAt(dev.x + 1, dev.y + 1) // into view
                            function act() { if (devCard.modelData.sink) Audio.setDefaultSink(dev.modelData); else Audio.setDefaultSource(dev.modelData); }
                            width: ListView.view.width
                            height: Appearance.sizes.fieldHeight
                            radius: Appearance.rounding.verysmall
                            color: dev.current ? Appearance.colors.colCurrent : devMouse.containsPress ? Appearance.colors.colLayer1Active : devMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Appearance.spacing.m
                                anchors.rightMargin: Appearance.spacing.m
                                spacing: Appearance.spacing.s
                                MaterialSymbol { text: dev.current ? "check" : devCard.modelData.sink ? "speaker" : "mic"; iconSize: 18; color: dev.current ? Appearance.colors.colCurrentIcon : Appearance.colors.colOnSurfaceVariant }
                                StyledText {
                                    id: devName
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: devCard.modelData.sink ? media.deviceName(dev.modelData) : Audio.friendlyDeviceName(dev.modelData)
                                    font.weight: dev.current ? Font.Medium : Font.Normal
                                    color: dev.current ? Appearance.colors.colOnCurrent : Appearance.colors.colOnSurface
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                }
                            }
                            MouseArea {
                                id: devMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: dev.act()
                            }
                        }
                    }
                }
            }
            DashCard {
                order: 4
                visible: Audio.outputAppNodes.length > 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                title: Translation.tr("Apps playing")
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
                            MaterialSymbol { // GNOME Settings › Sound, pavucontrol: mute one app
                                id: muteBtn
                                readonly property bool muted: appRow.modelData.audio?.muted ?? false
                                function flip(): void { if (appRow.modelData.audio) appRow.modelData.audio.muted = !muteBtn.muted; }
                                Accessible.role: Accessible.Button
                                Accessible.name: muteBtn.muted ? Translation.tr("Unmute") : Translation.tr("Mute")
                                Accessible.onPressAction: muteBtn.flip()
                                activeFocusOnTab: true
                                Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { muteBtn.flip(); event.accepted = true; } }
                                FocusRing { show: muteBtn.activeFocus }
                                HoverLayer { anchors.margins: -4; radius: Appearance.rounding.verysmall; hovered: muteMouse.containsMouse; pressed: muteMouse.pressed }
                                text: muted ? "volume_off" : "volume_up"
                                iconSize: 16
                                color: muted ? Appearance.colors.colError : Appearance.colors.colOnSurfaceVariant
                                MouseArea {
                                    id: muteMouse
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: muteBtn.flip()
                                }
                                PopupToolTip { extraVisibleCondition: muteMouse.containsMouse; text: muteBtn.Accessible.name }
                            }
                            StyledText {
                                text: `${Math.round((appRow.modelData.audio?.volume ?? 0) * 100)}%`
                                color: Appearance.colors.colOnSurfaceVariant
                                font.family: Appearance.font.family.numbers
                                font.pixelSize: Appearance.font.pixelSize.smaller
                            }
                        }
                        VolumeBar { Layout.fillWidth: true; audio: appRow.modelData.audio; label: `${Audio.appNodeDisplayName(appRow.modelData)}, ${Translation.tr("Volume")}` }
                    }
                }
            }
            PlayersCard { order: 4; visible: Audio.outputAppNodes.length === 0; Layout.fillWidth: true; Layout.fillHeight: true }
        }
    }
}
