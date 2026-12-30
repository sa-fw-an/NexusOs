import qs.modules.common
import qs.modules.common.models
import qs.modules.common.functions
import qs.modules.common.act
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

    // ---- the wallpapers before this one, the last at the end: whoever changed it (a page, the file dialog, another program).
    // A setup that brings its own wallpaper is not a change to undo, and neither is the -dark version of the same picture.
    property list<string> before: []
    readonly property bool canUndo: root.before.length > 0
    readonly property string now: Config.options.background.wallpaperPath
    property string last: ""
    property bool quiet: false // the next change is a setup's
    property list<string> undone: [] // asked for by undo() and not there yet; the script takes a moment, and two can be on the way
    onNowChanged: root.changedTo(root.now)
    function changedTo(path) {
        const was = root.last;
        root.last = path;
        const back = root.undone.indexOf(path);
        if (back !== -1) {
            root.undone = root.undone.slice(back + 1);
            return;
        }
        if (!Config.ready || was === "" || was === path || Setups.sameWall(was, path)) return;
        if (!root.quiet) root.before = [...root.before.filter(p => p !== path), was].slice(-20);
        root.quiet = false;
    }
    function undo() {
        const path = root.before[root.before.length - 1];
        if (!path || undoProc.running) return;
        root.before = root.before.slice(0, -1);
        undoProc.path = path;
        undoProc.exec(["test", "-f", path]);
    }
    Process {
        id: undoProc
        property string path: ""
        onExited: code => {
            if (code !== 0) {
                Act.say(Translation.tr("The wallpaper before is no longer there"), undoProc.path.split("/").pop());
                return;
            }
            const coming = [...root.undone]; // a copy, not a view of the list
            root.apply(undoProc.path); // clears the list
            root.undone = [...coming, undoProc.path];
        }
    }
    onPicked: {
        root.quiet = false;
        root.undone = [];
    }
    Connections {
        target: Setups
        function onSwitched() {
            root.before = [];
            root.quiet = Setups.wallComing !== "";
        }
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

    // of the folder that is open and the folders in it; while a search is typed, of what it shows
    function randomFromCurrentFolder(darkMode = Appearance.m3colors.darkmode) {
        const searching = root.searchQuery.trim() !== "";
        const shown = !searching ? [] : Array.from({ length: folderModel.count }, (_, i) => i).filter(i => !folderModel.isFolder(i)).map(i => folderModel.get(i, "filePath"));
        if (searching && shown.length === 0) return Act.say(Translation.tr("No wallpaper with this name"), root.searchQuery);
        randomProc.darkMode = darkMode;
        randomProc.exec(["bash", "-c", 'now=$1 dir=$2 exts=$3; shift 3; { if [ $# -gt 0 ]; then printf "%s\\0" "$@"; else find -L "$dir" -maxdepth 4 -regextype posix-extended -type f -iregex ".*\\.($exts)" -not -path "$dir/*/.*" -not -path "$dir/.*" -print0 2>/dev/null; fi; } | grep -zvxF -e "$now" | sort -zR | head -zn 1',
            "nexus", root.now || "-", root.effectiveDirectory, root.extensions.join("|"), ...shown]);
    }
    Process {
        id: randomProc
        property bool darkMode: true
        stdout: StdioCollector { id: randomOut }
        onExited: code => {
            if (code !== 0) return; // stopped: asked again meanwhile
            const path = randomOut.text.replace(/\0$/, "");
            if (path !== "") root.apply(path, randomProc.darkMode);
            else Act.say(Translation.tr("No other wallpaper in this folder"), root.effectiveDirectory.split("/").pop());
        }
    }

    Process {
        id: validateDirProc
        property string nicePath: ""
        property bool tell: false
        function setDirectoryIfValid(path, tell) {
            validateDirProc.tell = tell
            validateDirProc.nicePath = FileUtils.trimFileProtocol(path).replace(/^~(?=\/|$)/, Quickshell.env("HOME")).replace(/\/+$/, "")
            if (/^\/*$/.test(validateDirProc.nicePath)) validateDirProc.nicePath = "/";
            validateDirProc.exec([
                "sh", "-c", 'if [ -d "$1" ]; then echo dir; elif [ -f "$1" ]; then echo file; else echo gone; fi', "nexus", validateDirProc.nicePath
            ])
        }
        stdout: StdioCollector {
            onStreamFinished: {
                const result = text.trim()
                if (result === "dir") {
                    root.directory = root.folderUrl(validateDirProc.nicePath)
                } else if (result === "file") {
                    root.directory = root.folderUrl(FileUtils.parentDirectory(validateDirProc.nicePath))
                } else if (result === "gone" && validateDirProc.tell) { // "" = stopped: another folder was asked for
                    Act.say(Translation.tr("This folder is not there"), validateDirProc.nicePath)
                }
            }
        }
    }
    function setDirectory(path, tell = false) { // tell: the user asked for it, so say when it is not there
        validateDirProc.setDirectoryIfValid(path, tell)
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
        // [ ? * in the search are letters of a name, not a pattern
        nameFilters: root.extensions.map(ext => `*${searchQuery.replace(/[[?*]/g, "[$&]").split(" ").filter(s => s.length > 0).join("*")}*.${ext}`)
        showDirs: root.searchQuery.trim() === "" // the model filters pictures only: every folder stood between the finds
        showDotAndDotDot: false
        showOnlyReadable: true
        sortField: FolderListModel.Time
        sortReversed: false
    }

    // Thumbnail generation
    function generateThumbnail(size: string) {
        if (!["normal", "large", "x-large", "xx-large"].includes(size)) throw new Error("Invalid thumbnail size");
        root.shownSize = size
        thumbgenProc.running = false
        thumbgenProc.command = [root.wallthumbsScriptPath, "--size", size, "--progress", root.folderPath(root.directory)]
        root.thumbnailGenerationProgress = 0
        thumbgenProc.running = true
    }
    Process {
        id: thumbgenProc
        property string directory // of the run that goes on: the next one may be set already
        onStarted: directory = command[command.length - 1]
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
    property string shownSize: prewarmSize // what the page asked for last; it depends on the scale of the screen
    // only when something in the folder is newer than the last finished prewarm (stamp file in
    // ~/.cache/nexus), so a shell start with every thumbnail already made runs no python at all
    readonly property string prewarmStamp: `${FileUtils.trimFileProtocol(Directories.home)}/.cache/nexus/wallthumbs-prewarm.stamp`
    function prewarm() {
        if (prewarmProc.running) return;
        const dir = FileUtils.trimFileProtocol(root.defaultFolder.toString());
        prewarmProc.command = ["bash", "-c",
            'stamp="$1"; dir="$2"; shift 2; ' +
            'if [ -e "$stamp" ] && [ -z "$(find "$dir" -newer "$stamp" -print -quit 2>/dev/null)" ]; then exit 0; fi; ' +
            'mkdir -p "${stamp%/*}"; touch "$stamp.new"; ' + // the time of the start: a picture that comes while it runs is newer
            'if "$@"; then mv -f "$stamp.new" "$stamp"; else rm -f "$stamp.new"; fi',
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
        onTriggered: if (thumbgenProc.running) restart(); else root.generateThumbnail(root.shownSize) // the running one may have passed them by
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
