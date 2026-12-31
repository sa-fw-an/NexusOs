pragma ComponentBehavior: Bound
import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.settings.components

// Wallpaper: current picture, folders, browse / pick. Colours follow it only in Theme & colours > Auto.
SettingsPage {
    id: page
    title: Translation.tr("Wallpaper")

    readonly property string switchwall: Directories.wallpaperSwitchScriptPath
    readonly property var palette: Config.options.appearance.palette

    // For measurements over IPC (`qs -c nexus ipc call settings pageCall wallStats ""`)
    function wallStats() {
        return { folder: wallGrid.folder, count: wallGrid.fileCount, firstPaintMs: wallGrid.firstPaintMs,
                 allVisibleReadyMs: wallGrid.allReadyMs, ready: wallGrid.readyCount };
    }
    function wallFolder(name) {
        wallGrid.setFolder(name ? `${wallGrid.baseFolder}/${name}` : wallGrid.baseFolder);
        return wallGrid.folder;
    }

    SettingsGroup {
        visible: page.palette.source === "preset" || (page.palette.accentColor ?? "") !== ""
        SettingsRow {
            title: page.palette.source === "preset" ? Translation.tr("Colours come from a theme preset") : Translation.tr("Colours come from your accent colour")
            subtitle: Translation.tr("Changing the wallpaper keeps them. Choose Auto in Theme & colours to follow the wallpaper.")
            clickable: true
            showChevron: true
            onClicked: HyprSettings.navigateTo("Theme & colours")
        }
    }

    // ---------------------------------------------------------------- wallpaper
    SettingsGroup {
        SettingsRow {
            minHeight: 220
            belowContent: RowLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.l
                Rectangle {
                    Layout.preferredWidth: Math.max(160, Math.min(320, parent.width - Appearance.room(220))) // the two buttons keep their words
                    Layout.preferredHeight: width * 9 / 16
                    radius: Appearance.rounding.small
                    color: Appearance.colors.colLayer1
                    clip: true
                    layer.enabled: true
                    Image {
                        id: wallPreview
                        retainWhileLoading: true // the old picture stays until the new one is there
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        sourceSize.width: 640
                        autoTransform: true // a photo held upright, as on the desktop
                        source: FileUtils.fileUrl(Config.options.background.wallpaperPath)
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: Appearance.spacing.s
                    Repeater {
                        model: [
                            { icon: "folder_open", label: Translation.tr("Wallpaper browser"), sub: Translation.tr("See them all, large"), act: "browse" },
                            { icon: "cloud_download", label: Translation.tr("Get more"), sub: Translation.tr("The NexusOS collection online"), act: "more" },
                            { icon: "image", label: Translation.tr("Other file…"), sub: Translation.tr("Pick any picture"), act: "file" },
                            { icon: "undo", label: Translation.tr("Previous wallpaper"), sub: Translation.tr("Undo the last change"), act: "undo" }
                        ]
                        delegate: Rectangle {
                            id: act
                            required property var modelData
                            visible: modelData.act !== "undo" || Wallpapers.canUndo
                            Layout.fillWidth: true
                            implicitHeight: Math.max(56, actRow.implicitHeight + Appearance.spacing.s)
                            radius: Appearance.rounding.small
                            color: actMouse.pressed ? ColorUtils.over(Appearance.colors.colLayer2, Appearance.colors.colLayer2Active)
                                : actMouse.containsMouse ? ColorUtils.over(Appearance.colors.colLayer2, Appearance.colors.colLayer2Hover) : Appearance.colors.colLayer2
                            Behavior on color {
                                CAnim { baseDuration: Appearance.animation.motion.fastEffects }
                            }
                            RowLayout {
                                id: actRow
                                anchors.fill: parent
                                anchors.leftMargin: Appearance.spacing.s
                                anchors.rightMargin: Appearance.spacing.m
                                spacing: Appearance.spacing.m
                                MaterialShapeWrappedMaterialSymbol {
                                    shape: MaterialShape.Shape.Cookie9Sided
                                    text: act.modelData.icon
                                    iconSize: 20
                                    padding: Appearance.spacing.s
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    StyledText {
                                        text: act.modelData.label
                                        font.pixelSize: Appearance.font.pixelSize.small
                                        color: Appearance.colors.colOnLayer1
                                    }
                                    StyledText {
                                        Layout.fillWidth: true
                                        text: act.modelData.sub
                                        wrapMode: Text.Wrap
                                        font.pixelSize: Appearance.font.pixelSize.smallie // row subtitle = 13 px like every Settings row
                                        color: Appearance.colors.colSubtext
                                    }
                                }
                            }
                            KeyMouseArea {
                                id: actMouse
                                label: act.modelData.label
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (act.modelData.act === "browse")
                                        Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.global(\"quickshell:wallpaperSelectorToggle\")"]);
                                    else if (act.modelData.act === "more") {
                                        GlobalStates.wallpaperSelectorOnline = true;
                                        GlobalStates.wallpaperSelectorOpen = true;
                                    } else if (act.modelData.act === "undo")
                                        Wallpapers.undo();
                                    else
                                        wallFile.open();
                                }
                            }
                        }
                    }
                    Item { Layout.fillHeight: true }
                    StyledText {
                        Layout.fillWidth: true
                        text: (Config.options.background.wallpaperPath ?? "").split("/").pop()
                        elide: Text.ElideMiddle
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colSubtext
                    }
                }
            }
        }
        SettingsRow {
            title: Translation.tr("Your wallpapers")
            subtitle: Translation.tr("Pictures in ~/Pictures/Wallpapers and its folders. Click one to use it.")
            belowContent: WallpaperGrid {
                id: wallGrid
                Layout.fillWidth: true
                onChosen: path => { Wallpapers.expect(path); Wallpapers.picked(path); Quickshell.execDetached([page.switchwall, "--image", path]); }
            }
        }
        SettingsSwitchRow {
            title: Translation.tr("Use the system file picker in the wallpaper browser")
            checked: Config.options.wallpaperSelector.useSystemFileDialog
            onToggled: v => Config.options.wallpaperSelector.useSystemFileDialog = v
        }
    }

    // tint by the time of day (modules/ii/livingGrade)
    SettingsGroup {
        CfgSwitch {
            title: Translation.tr("Evening and night tint")
            subtitle: Translation.tr("The colours of the wallpaper get warmer towards evening and cooler at night.")
            path: "livingGrade.enable"
        }
        CfgSlider {
            visible: Config.options.livingGrade.enable
            title: Translation.tr("Strength of the tint")
            path: "livingGrade.strength"
            from: 0
            to: 100
            stepSize: 5
            factor: 100
            unit: "%"
        }
    }

    FilePicker {
        id: wallFile
        title: Translation.tr("Choose a wallpaper")
        images: true
        folder: `${Directories.pictures}/Wallpapers`.replace(/^file:\/\//, "")
        onAccepted: path => { Wallpapers.expect(path); Wallpapers.picked(path); Quickshell.execDetached([page.switchwall, "--image", path]); }
    }

}
