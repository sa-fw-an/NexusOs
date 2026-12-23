import qs.modules.common
import qs.modules.common.models
import qs.modules.common.functions
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
pragma Singleton
pragma ComponentBehavior: Bound

/**
 * Provides a list of wallpapers and an "apply" action that calls the existing
 * switchwall.sh script. Pretty much a limited file browsing service.
 */
Singleton {
    id: root

    property string thumbgenScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/thumbgen-venv.sh`
    property string generateThumbnailsMagickScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/generate-thumbnails-magick.sh`
    // NexusOS: fast niced vipsthumbnail generator (also used to pre-warm the whole wallpaper folder)
    property string wallthumbsScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/wallthumbs.sh`
    property alias directory: folderModel.folder
    readonly property string effectiveDirectory: FileUtils.trimFileProtocol(folderModel.folder.toString())
    property url defaultFolder: Qt.resolvedUrl(`${Directories.pictures}/Wallpapers`)
    property alias folderModel: folderModel // Expose for direct binding when needed
    property string searchQuery: ""
    readonly property list<string> extensions: [ // TODO: add videos
        "jpg", "jpeg", "png", "webp", "avif", "bmp", "svg"
    ]
    property list<string> wallpapers: [] // List of absolute file paths (without file://)
    readonly property bool thumbnailGenerationRunning: thumbgenProc.running
    property real thumbnailGenerationProgress: 0

    signal changed()
    signal thumbnailGenerated(directory: string)
    signal thumbnailGeneratedFile(filePath: string)

    function load () {} // For forcing initialization
    
    function openFallbackPicker(darkMode = Appearance.m3colors.darkmode) {
        // one picker at a time: a second request brings the open one to the front (-o: what the script starts and
        // leaves running does not hold the lock)
        Quickshell.execDetached(["sh", "-c", `flock -n -o -E 75 "$XDG_RUNTIME_DIR/nexus-wallpaper-picker.lock" "$1" --mode "$2"
            [ $? -eq 75 ] && hyprctl dispatch 'hl.dsp.focus({ window = "title:^(Choose wallpaper)$" })'`,
            "nexus", Directories.wallpaperSwitchScriptPath, darkMode ? "dark" : "light"]);
    }

    function apply(path, darkMode = Appearance.m3colors.darkmode) {
        if (!path || path.length === 0) return;
        Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", darkMode ? "dark" : "light", "--image", path]);
        root.changed()
    }

    Process {
        id: selectProc
        property string filePath: ""
        property bool darkMode: Appearance.m3colors.darkmode
        function select(filePath, darkMode = Appearance.m3colors.darkmode) {
            selectProc.filePath = filePath
            selectProc.darkMode = darkMode
            selectProc.exec(["test", "-d", FileUtils.trimFileProtocol(filePath)])
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                setDirectory(selectProc.filePath);
                return;
            }
            root.apply(selectProc.filePath, selectProc.darkMode);
        }
    }

    function select(filePath, darkMode = Appearance.m3colors.darkmode) {
        selectProc.select(filePath, darkMode);
    }

    function randomFromCurrentFolder(darkMode = Appearance.m3colors.darkmode) {
        if (folderModel.count === 0) return;
        const randomIndex = Math.floor(Math.random() * folderModel.count);
        const filePath = folderModel.get(randomIndex, "filePath");
        print("Randomly selected wallpaper:", filePath);
        root.select(filePath, darkMode);
    }

    Process {
        id: validateDirProc
        property string nicePath: ""
        function setDirectoryIfValid(path) {
            validateDirProc.nicePath = FileUtils.trimFileProtocol(path).replace(/\/+$/, "")
            if (/^\/*$/.test(validateDirProc.nicePath)) validateDirProc.nicePath = "/";
            validateDirProc.exec([
                "bash", "-c",
                `if [ -d "${validateDirProc.nicePath}" ]; then echo dir; elif [ -f "${validateDirProc.nicePath}" ]; then echo file; else echo invalid; fi`
            ])
        }
        stdout: StdioCollector {
            onStreamFinished: {
                    root.directory = Qt.resolvedUrl(validateDirProc.nicePath)
                const result = text.trim()
                if (result === "dir") {
                } else if (result === "file") {
                    root.directory = Qt.resolvedUrl(FileUtils.parentDirectory(validateDirProc.nicePath))
                } else {
                    // Ignore
                }
            }
        }
    }
    function setDirectory(path) {
        validateDirProc.setDirectoryIfValid(path)
    }
    function navigateUp() {
        folderModel.navigateUp()
    }
    function navigateBack() {
        folderModel.navigateBack()
    }
    function navigateForward() {
        folderModel.navigateForward()
    }

    // Folder model
    FolderListModelWithHistory {
        id: folderModel
        folder: Qt.resolvedUrl(root.defaultFolder)
        caseSensitive: false
        nameFilters: root.extensions.map(ext => `*${searchQuery.split(" ").filter(s => s.length > 0).map(s => `*${s}*`)}*.${ext}`)
        showDirs: true
        showDotAndDotDot: false
        showOnlyReadable: true
        sortField: FolderListModel.Time
        sortReversed: false
        // the `wallpapers` list was rebuilt with push() on every countChanged while the model filled
        // (O(n^2) with change signals) and nothing reads it; build it only when asked: listWallpapers()
    }
    function listWallpapers() {
        const out = [];
        for (let i = 0; i < folderModel.count; i++) {
            const path = folderModel.get(i, "filePath") || FileUtils.trimFileProtocol(folderModel.get(i, "fileURL"));
            if (path && path.length) out.push(path);
        }
        root.wallpapers = out;
        return out;
    }

    // Thumbnail generation
    function generateThumbnail(size: string) {
        if (!["normal", "large", "x-large", "xx-large"].includes(size)) throw new Error("Invalid thumbnail size");
        thumbgenProc.directory = root.directory
        thumbgenProc.running = false
        thumbgenProc.command = [root.wallthumbsScriptPath, "--size", size, "--progress", FileUtils.trimFileProtocol(root.directory)]
        // console.log("[Wallpapers] Updating thumbnails with command ", thumbgenProc.command.join(" "))
        root.thumbnailGenerationProgress = 0
        thumbgenProc.running = true
    }
    Process {
        id: thumbgenProc
        property string directory
        stdout: SplitParser {
            onRead: data => {
                // print("thumb gen proc:", data)
                let match = data.match(/PROGRESS (\d+)\/(\d+)/)
                if (match) {
                    const completed = parseInt(match[1])
                    const total = parseInt(match[2])
                    root.thumbnailGenerationProgress = completed / total
                }
                match = data.match(/FILE (.+)/)
                if (match) {
                    const filePath = match[1]
                    root.thumbnailGeneratedFile(filePath)
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            // print("[Wallpapers] Thumbnail generation completed with exit code", exitCode)
            root.thumbnailGenerated(thumbgenProc.directory)
        }
    }

    // Pre-warm thumbnails for the whole wallpaper folder (recursive, niced) after login, and again when files
    // appear in the folder being browsed, so the selector grid shows thumbnails at once.
    property string prewarmSize: "large"
    // only when something in the folder is newer than the last finished prewarm (stamp file in
    // ~/.cache/nexus), so a shell start with every thumbnail already made runs no python at all
    readonly property string prewarmStamp: `${FileUtils.trimFileProtocol(Directories.home)}/.cache/nexus/wallthumbs-prewarm.stamp`
    function prewarm() {
        if (prewarmProc.running) return;
        const dir = FileUtils.trimFileProtocol(root.defaultFolder.toString());
        prewarmProc.command = ["bash", "-c",
            'stamp="$1"; dir="$2"; shift 2; ' +
            'if [ -e "$stamp" ] && [ -z "$(find "$dir" -newer "$stamp" -print -quit 2>/dev/null)" ]; then exit 0; fi; ' +
            '"$@" && mkdir -p "${stamp%/*}" && touch "$stamp"',
            "prewarm", root.prewarmStamp, dir, root.wallthumbsScriptPath, "--size", root.prewarmSize, "--recursive", dir];
        prewarmProc.running = true;
    }
    Process { id: prewarmProc }
    Timer {
        running: true
        interval: 180000 // NexusOS perf: well after the login burst (was 45 s)
        onTriggered: root.prewarm()
    }
    Timer {
        id: newFilesDebounce
        interval: 3000
        onTriggered: if (!thumbgenProc.running) root.generateThumbnail(root.prewarmSize)
    }
    // files appearing in a folder that is already listed (not the model's own first fill at
    // startup or after navigating, which counted up from 0 and re-ran the generator on every start)
    property int lastCount: 0
    property bool settled: false
    Timer { id: settleTimer; interval: 5000; running: true; onTriggered: root.settled = true }
    Connections {
        target: folderModel
        function onCountChanged() {
            const grew = root.settled && folderModel.count > root.lastCount;
            root.lastCount = folderModel.count;
            if (grew) newFilesDebounce.restart();
        }
        function onFolderChanged() { root.settled = false; settleTimer.restart(); }
    }

    IpcHandler {
        target: "wallpapers"

        function apply(path: string): void {
            root.apply(path);
        }
    }
}
