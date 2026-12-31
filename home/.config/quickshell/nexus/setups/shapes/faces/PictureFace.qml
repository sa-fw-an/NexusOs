// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/ii/background/widgets/images/CustomImage.qml
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

// A picture in a Material shape: the wallpaper until a picture file is dropped on it. Each size has its own shape.
Item {
    id: root
    property string size: "m"
    property bool live: true
    property bool preview: false
    property var shape: root.size === "s" ? MaterialShape.Shape.Slanted : root.size === "m" ? MaterialShape.Shape.Square : MaterialShape.Shape.Cookie9Sided
    readonly property string own: kept.text().trim()
    onOwnChanged: picture.failed = false // another card got a new picture
    readonly property string wallpaper: /\.(mp4|webm|mkv|avi|mov)$/i.test(Config.options.background.wallpaperPath) ? Config.options.background.thumbnailPath : Config.options.background.wallpaperPath
    readonly property real side: Math.min(width, height)

    FileView {
        id: kept
        path: `${Quickshell.env("HOME")}/.local/state/nexusos/setup-picture`
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    MaterialShape { id: outline; anchors.centerIn: parent; implicitSize: root.side; shape: root.shape; color: Appearance.colors.colPrimaryContainer; layer.enabled: true }
    MaterialSymbol { anchors.centerIn: parent; visible: !picture.seen; text: "image"; iconSize: root.side / 3; color: Appearance.colors.colOnPrimaryContainer }
    Masked {
        anchors.fill: outline
        visible: picture.seen
        mask: outline
        Image {
            id: picture
            property bool failed: false
            property bool seen: false
            retainWhileLoading: true
            anchors.fill: parent
            autoTransform: true // a photo held upright
            source: FileUtils.fileUrl(root.own !== "" && !failed ? root.own : root.wallpaper)
            sourceSize: Qt.size(root.side * 1.5, root.side * 1.5)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            onStatusChanged: if (status === Image.Ready) seen = true; else if (status === Image.Error && root.own !== "") failed = true
        }
        Rectangle { anchors.fill: parent; visible: drop.containsDrag; color: Qt.alpha(Appearance.colors.colPrimary, 0.55) }
    }
    MaterialSymbol { anchors.centerIn: parent; visible: drop.containsDrag; text: "add_photo_alternate"; iconSize: root.side / 3; color: Appearance.colors.colOnPrimary }
    DropArea {
        id: drop
        anchors.fill: outline
        enabled: !root.preview
        keys: ["text/uri-list"]
        function fits(urls: var): bool { return urls.length === 1 && /^file:.*\.(png|jpe?g|webp|avif|bmp|gif)$/i.test(String(urls[0])); }
        onEntered: drag => drag.accepted = fits(drag.urls)
        onDropped: at => {
            if (!fits(at.urls)) return;
            picture.failed = false;
            kept.setText(decodeURIComponent(String(at.urls[0]).replace("file://", "")));
            at.accept(Qt.CopyAction);
        }
    }
}
