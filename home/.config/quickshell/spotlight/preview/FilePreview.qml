import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

// Spotlight file preview pane: the selected file's thumbnail, first lines or icon, then its
// metadata. References: macOS Spotlight's right-hand preview (Quick Look look: big preview, name, kind / size /
// modified / where below) and DankMaterialShell quickshell/Modals/DLauncherV2/FileLauncherPreview.qml (MIT, Avenge
// Media LLC): freedesktop thumbnail cache first, the image itself as the fallback, asynchronous + cache:false,
// capped sourceSize, stale-request guard. Text is read with a capped `head -c 16384` (never the whole file).
// Nothing is hidden or redacted. Click = open, right-click = the item's action panel (Open / Reveal / Copy path ...).
Item {
    id: root
    property string path: ""
    property bool isDir: false
    property string iconSource: ""
    property var tk                    // the Spotlight Tokens singleton (passed in: no singleton import from here)
    property color textColor: tk.colOnLayer1
    property string dateTimeFormat: ""   // the OS date + time format (Settings › Date & time); empty = locale short
    signal openRequested()
    signal menuRequested()

    // debounced: arrowing through the list doesn't spawn a reader per row
    property string shownPath: ""
    onPathChanged: debounce.restart()
    Component.onCompleted: debounce.restart()
    Timer { id: debounce; interval: 120; onTriggered: root.load() }

    readonly property string ext: {
        const n = root.shownPath.split("/").pop()
        const i = n.lastIndexOf(".")
        return i > 0 ? n.slice(i + 1).toLowerCase() : ""
    }
    readonly property bool isImage: !root.isDir && ["png", "jpg", "jpeg", "gif", "webp", "svg", "bmp", "avif", "tif", "tiff", "ico"].includes(root.ext)

    property string mime: ""
    property real size: -1
    property real mtime: 0
    property string body: ""          // first lines (text) or the folder listing
    property int entries: -1          // folder: number of items
    property string thumb: ""
    property bool thumbFailed: false
    property bool dead: false         // a link whose target is gone
    property bool gone: false         // moved or deleted since the list of files was made

    function uri(p) { return "file://" + p.split("/").map(encodeURIComponent).join("/") }   // # ? % in a name
    // freedesktop thumbnail spec: md5 of the file URI (DMS asks its FilesService; we look in the cache directly)
    function thumbFor(p) {
        const uri = "file://" + encodeURI(p).replace(/#/g, "%23").replace(/\?/g, "%3F")
        return Quickshell.env("HOME") + "/.cache/thumbnails/large/" + Qt.md5(uri) + ".png"
    }

    function load() {
        root.shownPath = root.path
        root.mime = ""; root.size = -1; root.mtime = 0; root.body = ""; root.entries = -1
        root.thumbFailed = false; root.gone = false; root.dead = false
        root.thumb = ""        // set once the reader knows whether the cached thumbnail exists (no "Cannot open" per row)
        if (!root.path) return
        if (reader.running) reader.dropped = true // it still delivers what it had read, after the new target is set
        reader.running = false
        reader.target = root.path
        reader.command = ["bash", "-c", `p="$1"
[ -f "$2" ] && [ "$(stat -Lc %Z -- "$p")" -le "$(stat -c %Y "$2")" ] && ! [ "$p" -nt "$2" ] && echo 1 || echo 0
[ -e "$p" ] || { [ -L "$p" ] && echo dead || echo gone; exit 0; }
stat -Lc '%s %Y' -- "$p" 2>/dev/null || echo "-1 0"
if [ -d "$p" ]; then echo "inode/directory"; ls -A -- "$p" 2>/dev/null | wc -l; echo; ls -Ap --group-directories-first -- "$p" 2>/dev/null | head -n 40; exit 0; fi
m=$(file -Lb --mime -- "$p" 2>/dev/null); c=\${m##*charset=}; m=\${m%%;*}; echo "$m"; echo; echo
case "$m:$c" in application/postscript:*|image/*|*:binary|*:) ;; *)
  case "$c" in us-ascii|utf-8|unknown-8bit) c=UTF-8 ;; esac
  head -c 16384 -- "$p" 2>/dev/null | iconv -c -f "$c" -t UTF-8 2>/dev/null | sed '1s/^\\xef\\xbb\\xbf//' | head -n 60 ;;
esac`, "sh", root.path, root.isDir ? "" : root.thumbFor(root.path)]
        reader.running = true
    }
    Process {
        id: reader
        property string target: ""
        property bool dropped: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (reader.dropped) { reader.dropped = false; return }
                if (reader.target !== root.shownPath) return // a newer selection already started
                const all = text.split("\n")
                const cached = all[0] === "1"
                const lines = all.slice(1)
                if (lines[0] === "gone") { root.gone = true; return }
                if (lines[0] === "dead") { root.dead = true; return }
                // cached freedesktop thumbnail first, the image itself as the fallback (DMS order)
                root.thumb = root.isDir ? "" : cached ? root.uri(root.thumbFor(root.shownPath)) : root.isImage ? root.uri(root.shownPath) : ""
                const sm = (lines[0] ?? "").split(" ")
                root.size = Number(sm[0] ?? -1)
                root.mtime = Number(sm[1] ?? 0)
                root.mime = lines[1] ?? ""
                if (root.mime === "inode/directory") root.entries = Number(lines[2] ?? -1)
                root.body = lines.slice(4).join("\n").replace(/\s+$/, "")
            }
        }
    }

    function place(p) { // the folder it is in; "~" only for the home folder itself, not for one on another disk
        const home = Quickshell.env("HOME"), folder = p.replace(/\/[^/]*$/, "")
        return folder === home || folder.startsWith(home + "/") ? "~" + folder.slice(home.length) : folder || "/"
    }
    function human(b) {
        if (b < 0) return ""
        const u = ["bytes", "KB", "MB", "GB", "TB"]
        let i = 0
        while (b >= 1000 && i < u.length - 1) { b /= 1000; i++ }
        return i === 0 ? `${b} bytes` : `${b.toFixed(b < 10 ? 1 : 0)} ${u[i]}`
    }
    readonly property string kindText: root.gone ? "It is not there any more" : root.dead ? "It points to something that is gone" : root.isDir || root.mime === "inode/directory" ? "Folder"
        : root.ext ? `${root.ext.toUpperCase()} file${root.mime ? " · " + root.mime : ""}` : (root.mime || "File")
    readonly property bool hasText: !root.isImage && root.body.length > 0
    readonly property bool showThumb: !root.hasText && !root.thumbFailed && root.thumb !== ""

    // ---- preview area
    Item {
        id: area
        anchors { left: parent.left; right: parent.right; top: parent.top; bottom: meta.top; margins: 10; bottomMargin: 8 }
        clip: true

        Image { // cached thumbnail, then the image itself (DMS fallback order)
            id: img
            anchors.fill: parent
            visible: root.showThumb && status === Image.Ready
            autoTransform: true // a photo held upright
            source: root.showThumb ? root.thumb : ""
            sourceSize.width: 520
            sourceSize.height: 520
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            cache: false
            smooth: true
            onStatusChanged: {
                if (status !== Image.Error) return
                const own = root.uri(root.shownPath)
                if (root.isImage && root.thumb !== own) root.thumb = own
                else root.thumbFailed = true
            }
        }
        Text { // first lines of a text file / folder listing, as they are
            anchors.fill: parent
            visible: root.hasText
            text: root.body
            textFormat: Text.PlainText
            wrapMode: Text.NoWrap
            elide: Text.ElideRight
            font.family: root.isDir || root.mime === "inode/directory" ? root.tk.font.main : root.tk.font.mono
            font.pixelSize: root.tk.pixelSize.smaller
            lineHeight: 1.15
            color: root.textColor
        }
        IconImage { // anything else: the big file-type icon
            anchors.centerIn: parent
            visible: !root.hasText && !img.visible
            implicitSize: Math.min(96, parent.height * 0.6)
            source: root.iconSource
        }
    }

    // ---- metadata (macOS Spotlight preview footer)
    Column {
        id: meta
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12 }
        spacing: 3
        Rectangle { width: parent.width; height: 1; color: root.tk.card.border }
        Item { width: 1; height: 4 }
        Text {
            width: parent.width
            text: root.shownPath.split("/").pop()
            textFormat: Text.PlainText
            wrapMode: Text.WrapAnywhere
            maximumLineCount: 2
            elide: Text.ElideRight
            font.family: root.tk.font.main
            font.pixelSize: root.tk.pixelSize.smallie
            font.weight: Font.Medium
            color: root.textColor
        }
        Repeater {
            model: [
                root.kindText,
                root.entries >= 0 ? `${root.entries} item${root.entries === 1 ? "" : "s"}` : root.human(root.size),
                root.mtime > 0 ? "Modified " + Qt.formatDateTime(new Date(root.mtime * 1000), root.dateTimeFormat || Qt.locale().dateTimeFormat(Locale.ShortFormat)) : "",
                root.place(root.shownPath)
            ].filter(s => s)
            delegate: Text {
                required property string modelData
                width: meta.width
                text: modelData
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                font.family: root.tk.font.main
                font.pixelSize: root.tk.pixelSize.smaller
                color: root.tk.colSubtext
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => mouse.button === Qt.RightButton ? root.menuRequested() : root.openRequested()
    }
}
