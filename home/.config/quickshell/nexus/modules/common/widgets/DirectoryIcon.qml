import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.themeicons

// From https://github.com/caelestia-dots/shell with modifications.
// License: GPLv3

StyledImage {
    id: root
    required property var fileModelData
    asynchronous: true
    fillMode: Image.PreserveAspectFit

    source: {
        if (!fileModelData.fileIsDir)
            return ThemeIcons.path("application-x-zerosize");

        // by its kind, not by its name: that is "Bilder" or "Musique" elsewhere
        const kind = ["documents", "downloads", "music", "pictures", "videos"].find(k => FileUtils.trimFileProtocol(Directories[k]) === fileModelData.filePath);
        if (kind) return ThemeIcons.path(`folder-${kind}`);

        return ThemeIcons.path("inode-directory");
    }

    onStatusChanged: {
        if (status === Image.Error)
            source = ThemeIcons.path("error");
    }

    Process {
        running: !fileModelData.fileIsDir
        command: ["file", "-L", "--mime", "-b", fileModelData.filePath]
        stdout: StdioCollector {
            onStreamFinished: {
                const mime = text.split(";")[0].replace("/", "-");
                root.source = Images.validImageTypes.some(t => mime === `image-${t}`) ? fileModelData.fileUrl : ThemeIcons.path(mime, "image-missing");
            }
        }
    }
}
