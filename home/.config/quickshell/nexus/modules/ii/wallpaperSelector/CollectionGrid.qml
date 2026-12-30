pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.effects
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell

// The online collection as small pictures; choosing one downloads it and sets it.
Item {
    id: root
    property int columns: 4
    property real cellRatio: 4 / 3
    property real bottomMargin: 0
    property bool darkMode: true
    property alias currentIndex: grid.currentIndex

    function moveSelection(delta: int): void {
        grid.currentIndex = Math.max(0, Math.min(grid.count - 1, grid.currentIndex + delta));
        grid.positionViewAtIndex(grid.currentIndex, GridView.Contain);
    }
    function activateCurrent(): void { WallpaperCollection.choose(WallpaperCollection.found[grid.currentIndex], root.darkMode); }

    Component.onCompleted: {
        WallpaperCollection.query = "";
        WallpaperCollection.error = "";
        WallpaperCollection.load();
    }

    GridView {
        id: grid
        anchors.fill: parent
        cellWidth: width / root.columns
        cellHeight: cellWidth / root.cellRatio
        bottomMargin: root.bottomMargin
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: WallpaperCollection.found
        onModelChanged: currentIndex = 0
        ScrollBar.vertical: StyledScrollBar {}

        delegate: MouseArea {
            id: tile
            required property var modelData
            required property int index
            readonly property bool chosen: index === grid.currentIndex || containsMouse
            readonly property bool fetching: WallpaperCollection.fetching === modelData.file
            width: grid.cellWidth
            height: grid.cellHeight
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: grid.currentIndex = index
            onClicked: root.activateCurrent()

            Rectangle {
                anchors.fill: parent
                anchors.margins: Appearance.sizes.wallpaperSelectorItemMargins
                radius: Appearance.rounding.normal
                color: tile.chosen ? Appearance.colors.colSelected : ColorUtils.transparentize(Appearance.colors.colPrimaryContainer)
                Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Appearance.sizes.wallpaperSelectorItemPadding
                    spacing: Appearance.spacing.xs

                    Rectangle {
                        id: frame
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Appearance.rounding.small
                        color: Appearance.colors.colLayer2

                        Image {
                            anchors.fill: parent
                            source: WallpaperCollection.preview(tile.modelData.file)
                            asynchronous: true
                            readonly property real dpr: (QsWindow.window as QsWindow)?.devicePixelRatio ?? 1
                            sourceSize: Qt.size(Math.ceil(grid.cellWidth * dpr), Math.ceil(grid.cellHeight * dpr))
                            fillMode: Image.PreserveAspectCrop
                            opacity: status === Image.Ready ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 160 } }
                            layer.enabled: true
                            layer.effect: OpacityMask {
                                maskSource: Rectangle { width: frame.width; height: frame.height; radius: frame.radius }
                            }
                        }
                        Rectangle {
                            anchors.fill: parent
                            radius: frame.radius
                            visible: tile.fetching
                            color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.35)
                            StyledProgressBar {
                                anchors.centerIn: parent
                                width: parent.width * 0.7
                                value: WallpaperCollection.progress
                            }
                        }
                    }
                    StyledText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: tile.chosen ? Appearance.colors.colOnSelected : Appearance.colors.colOnLayer0
                        text: `${tile.modelData.width} × ${tile.modelData.height}  ·  ${(tile.modelData.bytes / 1048576).toFixed(1)} MB`
                    }
                }
            }
        }
    }

    ColumnLayout {
        anchors.centerIn: parent
        visible: grid.count === 0
        spacing: Appearance.spacing.s
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            color: Appearance.colors.colSubtext
            text: WallpaperCollection.loading ? Translation.tr("Loading the collection…")
                : WallpaperCollection.all.length > 0 ? Translation.tr("No wallpaper with this name")
                : Translation.tr("The collection could not be loaded. Check the internet connection.")
        }
        RippleButton {
            Layout.alignment: Qt.AlignHCenter
            visible: !WallpaperCollection.loading && WallpaperCollection.all.length === 0
            buttonRadius: Appearance.rounding.full
            implicitHeight: 36
            implicitWidth: again.implicitWidth + 32
            onClicked: WallpaperCollection.load()
            contentItem: StyledText { id: again; horizontalAlignment: Text.AlignHCenter; text: Translation.tr("Try again") }
        }
    }
}
