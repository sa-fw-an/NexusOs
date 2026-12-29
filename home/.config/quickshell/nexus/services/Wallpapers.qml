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
 * switchwall.sh script.
 */
Singleton {
    id: root

    // fast niced vipsthumbnail generator (also used to pre-warm the whole wallpaper folder)
    property string wallthumbsScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/wallthumbs.sh`
    property alias directory: folderModel.folder
    readonly property string effectiveDirectory: root.folderPath(folderModel.folder)
    property url defaultFolder: Qt.resolvedUrl(`${Directories.pictures}/Wallpapers`)
    property alias folderModel: folderModel // Expose for direct binding when needed
    property string searchQuery: ""
    readonly property list<string> extensions: [
        "jpg", "jpeg", "png", "webp", "avif", "bmp", "svg"
    ]
    readonly property bool thumbnailGenerationRunning: thumbgenProc.running
    property real thumbnailGenerationProgress: 0

    signal changed()
    signal picked(path: string) // chosen by the user, before it is the wallpaper (Setups keeps it with the setup it was chosen in)
    signal thumbnailGenerated(directory: string)
    signal thumbnailGeneratedFile(filePath: string)

    function load () {} // For forcing initialization

    // FolderListModel decodes a folder address twice (QQuickFolderListModelPrivate::resolvePath), so "#", "?" and "%" in
    // a name are encoded twice. folderPath is the way back: the plain path of the folder that is listed.
    function folderUrl(path) {
        return Qt.resolvedUrl(path.replace(/[%#?]/g, c => encodeURIComponent(encodeURIComponent(c))));
    }
    function folderPath(url) {
        const decoded = t => t.replace(/(%[0-9a-f]{2})+/gi, x => { try { return decodeURIComponent(x); } catch (e) { return x; } });
        return decoded(decoded(FileUtils.trimFileProtocol(url)));
    }
    
    function openFallbackPicker(darkMode = Appearance.m3colors.darkmode) {
        // one picker at a time: a second request brings the open one to the front (-o: what the script starts and
        // leaves running does not hold the lock)
        Quickshell.execDetached(["sh", "-c", `flock -n -o -E 75 "$XDG_RUNTIME_DIR/nexus-wallpaper-picker.lock" "$1" --mode "$2"
            [ $? -eq 75 ] && hyprctl eval 'hl.dispatch(hl.dsp.focus({ window = "title:^(Choose wallpaper)$" })); hl.dispatch(hl.dsp.window.bring_to_top())'`,
            "nexus", Directories.wallpaperSwitchScriptPath, darkMode ? "dark" : "light"]);
    }

    // The picture that will probably be next: the desktop starts to read it while the script still works on the setting.
    // Forgotten after a moment when it is not chosen after all.
    property string coming: ""
    function expect(path) {
        if (!path || !root.extensions.some(e => path.toLowerCase().endsWith("." + e))) return;
        root.coming = path;
        forget.restart();
    }
    Timer { id: forget; interval: 3000; onTriggered: root.coming = "" }

    function apply(path, darkMode = Appearance.m3colors.darkmode) {
        if (!path || path.length === 0) return;
        root.expect(path);
        root.picked(path);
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
        root.select(filePath, darkMode);
    }

    Process {
        id: validateDirProc
        property string nicePath: ""
        function setDirectoryIfValid(path) {
            validateDirProc.nicePath = FileUtils.trimFileProtocol(path).replace(/\/+$/, "")
            if (/^\/*$/.test(validateDirProc.nicePath)) validateDirProc.nicePath = "/";
            validateDirProc.exec([
                "sh", "-c", 'if [ -d "$1" ]; then echo dir; elif [ -f "$1" ]; then echo file; fi', "nexus", validateDirProc.nicePath
            ])
        }
        stdout: StdioCollector {
            onStreamFinished: {
                const result = text.trim() // "" = no such folder: stay
                if (result === "dir") {
                    root.directory = root.folderUrl(validateDirProc.nicePath)
                } else if (result === "file") {
                    root.directory = root.folderUrl(FileUtils.parentDirectory(validateDirProc.nicePath))
                }
            }
        }
    }
    function setDirectory(path) {
        validateDirProc.setDirectoryIfValid(path)
    }
    function navigateUp() {
        root.setDirectory(FileUtils.parentDirectory(root.effectiveDirectory))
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
        nameFilters: root.extensions.map(ext => `*${searchQuery.split(" ").filter(s => s.length > 0).join("*")}*.${ext}`)
        showDirs: true
        showDotAndDotDot: false
        showOnlyReadable: true
        sortField: FolderListModel.Time
        sortReversed: false
    }

    // Thumbnail generation
    function generateThumbnail(size: string) {
        if (!["normal", "large", "x-large", "xx-large"].includes(size)) throw new Error("Invalid thumbnail size");
        thumbgenProc.directory = root.folderPath(root.directory)
        thumbgenProc.running = false
        thumbgenProc.command = [root.wallthumbsScriptPath, "--size", size, "--progress", thumbgenProc.directory]
        root.thumbnailGenerationProgress = 0
        thumbgenProc.running = true
    }
    Process {
        id: thumbgenProc
        property string directory
        stdout: SplitParser {
            onRead: data => {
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
        interval: 180000 // well after the login burst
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
