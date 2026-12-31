pragma Singleton

import qs.modules.common
import qs.modules.common.functions
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property string firstRunFilePath: FileUtils.trimFileProtocol(`${Directories.state}/user/first_run.txt`) // rm / echo got a file:// path
    readonly property bool finished: firstRunFileView.loaded // the setup was completed or skipped (welcome.qml writes the file)
    property string defaultWallpaperPath: FileUtils.trimFileProtocol(`${Directories.assetsPath}/images/default_wallpaper.png`)
    property string welcomeQmlPath: FileUtils.trimFileProtocol(Quickshell.shellPath("welcome.qml"))

    function load() {
        firstRunFileView.reload()
    }

    function handleFirstRun() {
        // The default wallpaper once ever, the setup once per login: it comes back at the next one when its window was only closed,
        // but not when the shell starts or reloads again in between.
        Quickshell.execDetached(["bash", "-c", `if [ ! -e "$1" ]; then mkdir -p "\${1%/*}"; : > "$1"; { "$HOME/.config/nexusos/theme/first-look.sh"; "$2" "$3"; } & fi
r="$XDG_RUNTIME_DIR/nexus-welcome-$HYPRLAND_INSTANCE_SIGNATURE"; [ ! -e "$r" ] || exit 0; : > "$r"; exec qs -p "$4"`,
            "welcome", root.firstRunFilePath.replace(/[^/]*$/, "welcome_shown"), Directories.wallpaperSwitchScriptPath, root.defaultWallpaperPath, root.welcomeQmlPath])
    }

    FileView {
        id: firstRunFileView
        path: Qt.resolvedUrl(firstRunFilePath)
        printErrors: false // missing until the setup is done
        watchChanges: true
        onFileChanged: reload()
        property bool asked: false
        onLoadFailed: (error) => {
            if (error == FileViewError.FileNotFound && !asked) {
                asked = true
                root.handleFirstRun()
            }
        }
    }
}
