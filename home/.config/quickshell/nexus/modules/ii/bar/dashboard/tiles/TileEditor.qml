pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import QtQuick
import QtQuick.Layouts
import Quickshell

// "Edit quick toggles" over the Overview's right column, like the Wi-Fi / Bluetooth picker (DashPicker.qml): the shown
// tiles first, in order, with up / down; then the rest. Minus and plus remove or add a tile. Saved at once.
Rectangle {
    id: root
    signal closed()
    radius: Appearance.rounding.card
    color: Appearance.m3colors.m3surfaceContainerLow // the panel surface: covers the column's cards
    clip: true
    MouseArea { anchors.fill: parent } // keeps clicks off the cards underneath

    ColumnLayout {
        anchors.fill: parent
        spacing: Appearance.spacing.s

        SurfaceHeader {
            Layout.fillWidth: true
            leftPadding: 0
            rightPadding: 0
            title: Translation.tr("Quick toggles")
            leading: HeaderIconButton {
                icon: Translation.rightToLeft ? "arrow_forward" : "arrow_back"
                tooltip: Translation.tr("Back")
                onClicked: root.closed()
            }
            HeaderIconButton {
                visible: JSON.stringify(TileCatalog.ids) !== JSON.stringify(TileCatalog.defaults)
                icon: "restart_alt"
                tooltip: Translation.tr("Reset to default")
                onClicked: TileCatalog.save(TileCatalog.defaults)
            }
        }
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            StyledFlickable {
                width: parent.width
                height: Math.floor(parent.height / 48) * 48 // ends on a whole row
                clip: true
                contentHeight: lists.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                ColumnLayout {
                    id: lists
                    width: parent.width
                    spacing: 0
                    // two lists with add / remove buttons: a switch here looked like the tile's own on / off state
                    // (DankMaterialShell CcWidgetLibrary, macOS Control Centre)
                    Repeater {
                        model: [
                            { title: Translation.tr("Shown"), shown: true, empty: Translation.tr("No tiles. Add one from the list below.") },
                            { title: Translation.tr("Not shown"), shown: false, empty: Translation.tr("Every tile is shown.") }
                        ]
                        delegate: ColumnLayout {
                            id: part
                            required property var modelData
                            readonly property var ids: part.modelData.shown ? TileCatalog.ids : TileCatalog.hiddenIds
                            Layout.fillWidth: true
                            spacing: 0
                            StyledText {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 48
                                Layout.leftMargin: Appearance.spacing.xs
                                verticalAlignment: Text.AlignVCenter
                                text: part.modelData.title
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                font.weight: Font.Medium
                                color: Appearance.colors.colOnLayer1
                            }
                            Card {
                                Layout.fillWidth: true
                                implicitHeight: rows.implicitHeight
                                ColumnLayout {
                                    id: rows
                                    width: parent.width
                                    spacing: 0
                                    SettingsRow {
                                        visible: part.ids.length === 0
                                        minHeight: 48
                                        subtitle: part.modelData.empty
                                    }
                                    Repeater {
                                        model: ScriptModel { values: part.ids }
                                        delegate: SettingsRow {
                                            id: row
                                            required property string modelData
                                            readonly property var tile: TileCatalog.info(row.modelData)
                                            readonly property int pos: TileCatalog.ids.indexOf(row.modelData) // -1 = not shown
                                            minHeight: 48
                                            icon: row.tile?.icon ?? ""
                                            iconColor: Appearance.colors.colOnLayer1
                                            title: row.tile?.name ?? ""
                                            RowLayout {
                                                spacing: 0
                                                HeaderIconButton {
                                                    visible: part.modelData.shown
                                                    implicitWidth: 28; implicitHeight: 28
                                                    icon: "arrow_upward"; iconSize: 18
                                                    tooltip: Translation.tr("Move up")
                                                    enabled: row.pos > 0
                                                    opacity: enabled ? 1 : 0.3
                                                    onClicked: TileCatalog.move(row.modelData, -1)
                                                }
                                                HeaderIconButton {
                                                    visible: part.modelData.shown
                                                    implicitWidth: 28; implicitHeight: 28
                                                    icon: "arrow_downward"; iconSize: 18
                                                    tooltip: Translation.tr("Move down")
                                                    enabled: row.pos < TileCatalog.ids.length - 1
                                                    opacity: enabled ? 1 : 0.3
                                                    onClicked: TileCatalog.move(row.modelData, 1)
                                                }
                                                HeaderIconButton {
                                                    implicitWidth: 28; implicitHeight: 28
                                                    icon: part.modelData.shown ? "remove" : "add"; iconSize: 18
                                                    tooltip: part.modelData.shown ? Translation.tr("Remove %1").arg(row.title) : Translation.tr("Add %1").arg(row.title)
                                                    onClicked: TileCatalog.setShown(row.modelData, !part.modelData.shown)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
