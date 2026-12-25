pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Icon by name, in the tint of the wallpaper. Use it instead of Quickshell.iconPath(): that one gives
 * image://icon/NAME, which QML and Qt keep in memory under the name, so a new wallpaper left the old colours on
 * screen until the shell restarted. Here an icon that carries the tint has a path with the tint in it
 * (theme/nexus-icons.py writes the list when the new icons are complete), so every place that shows it follows.
 * All other icons come from Quickshell.iconPath() as before.
 *
 * Source: ~/.config/nexusos/shared-qml/, copied to the shells by sync.sh.
 */
Singleton {
    id: root
    property string dir: ""
    property var tinted: ({}) // icon name -> path below dir, without .svg

    // the second argument as in Quickshell.iconPath(): true = "" for an icon that is missing, or the name of a substitute
    function path(name, other) {
        const own = n => typeof n === "string" && root.tinted.hasOwnProperty(n) ? `file://${root.dir}/${root.tinted[n]}.svg` : "";
        if (own(name)) return own(name);
        if (typeof other === "string") return own(other) && Quickshell.iconPath(name ?? "", true) === "" ? own(other) : Quickshell.iconPath(name ?? "", other);
        return other === undefined ? Quickshell.iconPath(name ?? "") : Quickshell.iconPath(name ?? "", other);
    }

    FileView {
        // beside colors.json: a file is only noticed when its folder exists already
        path: `${Quickshell.env("HOME")}/.local/state/quickshell/user/generated/icons.txt`
        blockLoading: true
        watchChanges: true
        printErrors: false // not there before the first wallpaper change
        onFileChanged: reload()
        onLoaded: {
            const lines = text().trim().split("\n");
            const map = {};
            for (const l of lines.slice(1)) {
                const n = l.slice(l.lastIndexOf("/") + 1);
                if (!(n in map)) map[n] = l;
            }
            root.dir = lines[0];
            root.tinted = map;
        }
    }
}
