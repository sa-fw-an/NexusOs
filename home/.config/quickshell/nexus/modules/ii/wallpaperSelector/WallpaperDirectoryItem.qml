import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import qs.modules.common.effects

MouseArea {
    id: root
    required property var fileModelData
    property bool useThumbnail: Images.isValidImageByName(fileModelData.fileName)

    property alias colBackground: background.color
    property alias colText: wallpaperItemName.color
    property alias radius: background.radius
    property alias margins: background.anchors.margins
    property alias padding: wallpaperItemColumnLayout.anchors.margins
    margins: Appearance.sizes.wallpaperSelectorItemMargins
    padding: Appearance.sizes.wallpaperSelectorItemPadding

    signal activated()

    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.activated()

    Rectangle {
        id: background
        anchors.fill: parent
        radius: Appearance.rounding.normal
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        HoverLayer { hovered: root.pressed; pressed: root.pressed } // the hover has its own colour

        ColumnLayout {
            id: wallpaperItemColumnLayout
            anchors.fill: parent
            spacing: Appearance.spacing.xs

            Item {
                id: wallpaperItemImageContainer
                Layout.fillHeight: true
                Layout.fillWidth: true

                Rectangle { // placeholder while the thumbnail loads or is being generated
                    anchors.fill: parent
                    visible: root.useThumbnail && !(thumbnailImageLoader.item?.status === Image.Ready)
                    radius: Appearance.rounding.small
                    color: Appearance.colors.colLayer2
                    opacity: 0.6
                }

                Loader {
                    id: thumbnailShadowLoader
                    active: thumbnailImageLoader.active && thumbnailImageLoader.item.status === Image.Ready
                    anchors.fill: thumbnailImageLoader
                    sourceComponent: StyledRectangularShadow {
                        target: thumbnailImageLoader
                        anchors.fill: undefined
                        radius: Appearance.rounding.small
                    }
                }

                Loader {
                    id: thumbnailImageLoader
                    anchors.fill: parent
                    active: root.useThumbnail
                    sourceComponent: ThumbnailImage {
                        id: thumbnailImage
                        generateThumbnail: false
                        sourcePath: fileModelData.filePath

                        cache: false // a picture that was replaced keeps its thumbnail's name
                        fillMode: Image.PreserveAspectCrop
                        clip: true

                        Connections {
                            target: Wallpapers
                            function onThumbnailGenerated(directory) {
                                if (thumbnailImage.status !== Image.Error) return;
                                if (FileUtils.parentDirectory(thumbnailImage.sourcePath) !== FileUtils.trimFileProtocol(directory)) return;
                                thumbnailImage.source = "";
                                thumbnailImage.source = Qt.binding(() => thumbnailImage.thumbnailPath);
                            }
                            function onThumbnailGeneratedFile(filePath) {
                                if (FileUtils.trimFileProtocol(thumbnailImage.sourcePath) !== filePath) return; // plain paths: "#" and "%" belong to a name
                                thumbnailImage.source = "";
                                thumbnailImage.source = Qt.binding(() => thumbnailImage.thumbnailPath);
                            }
                        }

                        layer.enabled: true
                        layer.effect: OpacityMask {
                            maskSource: Rectangle {
                                width: wallpaperItemImageContainer.width
                                height: wallpaperItemImageContainer.height
                                radius: Appearance.rounding.small
                            }
                        }
                    }
                }

                Loader {
                    id: iconLoader
                    active: !root.useThumbnail
                    anchors.fill: parent
                    sourceComponent: DirectoryIcon {
                        fileModelData: root.fileModelData
                    }
                }
            }

            StyledText {
                id: wallpaperItemName
                Layout.fillWidth: true
                Layout.leftMargin: Appearance.spacing.s
                Layout.rightMargin: Appearance.spacing.s

                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
                text: fileModelData.fileName
            }
        }
    }
}
