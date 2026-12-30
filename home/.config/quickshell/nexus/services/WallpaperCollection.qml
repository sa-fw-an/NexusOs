pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// The online wallpaper collection (github.com/sa-fw-an/nexusos-wallpapers): index.json lists the pictures,
// previews/<file>.webp are the small ones. A picture is downloaded to ~/Pictures/Wallpapers/nexusos when it is chosen.
Singleton {
    id: root
    readonly property string page: "https://github.com/sa-fw-an/nexusos-wallpapers"
    readonly property string source: "https://raw.githubusercontent.com/sa-fw-an/nexusos-wallpapers/main"
    readonly property string folder: Setups.wallpapers

    property var all: [] // { file, width, height, bytes }
    property double loadedAt: 0
    property string query: ""
    readonly property var found: {
        const words = root.query.toLowerCase().split(" ").filter(w => w !== "");
        return words.length === 0 ? root.all : root.all.filter(p => words.every(w => p.file.toLowerCase().includes(w)));
    }
    readonly property bool loading: index.running
    property string error: ""
    property string fetching: "" // the file being downloaded
    property real progress: 0

    function link(path: string): string { return `${root.source}/${path.split("/").map(encodeURIComponent).join("/")}`; }
    function preview(file: string): string { return root.link(`previews/${file}.webp`); }
    function target(file: string): string { return `${root.folder}/${file.split("/").pop()}`; }

    function load(): void {
        if (index.running || root.all.length > 0 && Date.now() - root.loadedAt < 24 * 3600 * 1000) return; // the desktop runs for weeks: new pictures come in
        root.error = "";
        index.running = true;
    }
    Process {
        id: index
        command: ["curl", "-fsSL", "--proto", "=https", "--max-filesize", "5M", "--connect-timeout", "8", "--max-time", "30", root.link("index.json")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const list = text !== "" ? JSON.parse(text) : [];
                    if (list.length > 0 && JSON.stringify(list) !== JSON.stringify(root.all)) root.all = list;
                    if (list.length > 0) root.loadedAt = Date.now();
                } catch (e) { console.warn("[WallpaperCollection]", e); }
            }
        }
        onExited: code => { if (code !== 0 && root.all.length === 0) root.error = "offline"; }
    }

    // a new choice replaces the one that is still downloading
    function choose(picture: var, darkMode: bool): void {
        if (!picture || root.fetching === picture.file) return;
        root.error = "";
        root.progress = 0;
        get.picture = picture;
        get.darkMode = darkMode;
        root.fetching = picture.file;
        get.exec(["bash", "-c", `
            to=$1; part="$to.part"
            [ "$(stat -c %s "$to" 2>/dev/null)" = "$3" ] && exit 0
            [ ! -e "$to" ] || exit 3
            mkdir -p "\${to%/*}" || exit 1
            trap 'kill $! 2>/dev/null; rm -f "$part"' EXIT
            trap 'exit 143' TERM
            curl -fsSL --proto =https --max-filesize "$3" --connect-timeout 8 --speed-limit 1000 --speed-time 20 -o "$part" "$2" &
            while kill -0 $! 2>/dev/null; do stat -c %s "$part" 2>/dev/null; sleep .2; done
            wait $! && [ "$(stat -c %s "$part")" = "$3" ] && mv -n "$part" "$to"`,
            "nexus", root.target(picture.file), root.link(picture.file), String(picture.bytes)]);
    }
    function stop(): void { // something else was chosen meanwhile
        if (root.fetching === "") return;
        root.fetching = "";
        get.running = false;
    }
    Connections { target: Wallpapers; function onPicked(path: string) { root.stop(); } }
    Connections { target: Setups; function onSwitched() { root.stop(); } }
    Process {
        id: get
        property var picture: null
        property bool darkMode: true
        stdout: SplitParser { onRead: size => root.progress = Math.min(1, Number(size) / Math.max(1, get.picture.bytes)) }
        onExited: code => {
            if (code === 143 || code === 15 || root.fetching === "") return;
            const file = root.fetching;
            root.fetching = "";
            if (code === 0) Wallpapers.apply(root.target(file), get.darkMode);
            else root.error = code === 3 ? "exists" : "download";
        }
    }
}
