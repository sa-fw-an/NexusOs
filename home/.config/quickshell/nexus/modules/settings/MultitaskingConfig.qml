import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Multitasking")

    readonly property var hs: HyprSettings

    // "Reopen windows after a restart": hypr/custom/session.lua keeps the list, ~/.local/bin/nexus-session opens it
    readonly property string sessionTool: `${Quickshell.env("HOME")}/.local/bin/nexus-session`
    property bool reopen: false
    function setReopen(on) {
        page.reopen = on;
        runner.run([page.sessionTool, on ? "on" : "off"], () => page.readReopen());
    }
    function readReopen() { runner.run([page.sessionTool, "status"], (code, out) => page.reopen = out.trim() === "on"); }
    function reopenState() { return page.reopen; } // for tests over IPC (settings pageCall)
    Runner { id: runner }
    Component.onCompleted: page.readReopen()

    // floating or tiling windows: hypr/custom/tiling.lua does it and writes the choice down ("tiling scroll")
    readonly property string layoutNow: {
        const m = /^tiling ?([a-z]*)/.exec(layoutFile.text());
        return m ? m[1] || "auto" : "float";
    }
    readonly property var layoutText: ({
        float: Translation.tr("Windows lie where you put them, each with minimise, maximise and close."),
        auto: Translation.tr("Windows share the screen. Each new one splits the space of the window you are in."),
        main: Translation.tr("One large window, the others beside it."),
        scroll: Translation.tr("Windows stand side by side on a long strip that slides along. None gets squeezed."),
        one: Translation.tr("Every window fills the screen. Step through them with Super and the arrow keys.")
    })
    function setLayout(id) {
        const code = id === "float" ? "NXTILE.set(false)" : `NXTILE.pick("${id}")`;
        Quickshell.execDetached(["hyprctl", "eval", `if NXTILE then ${code} end`]);
    }
    FileView {
        id: layoutFile
        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/nexus/window-layout`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
    }

    SettingsGroup {
        title: Translation.tr("Window layout")
        SettingsRow {
            title: Translation.tr("How windows are arranged")
            subtitle: page.layoutText[page.layoutNow] ?? ""
            dimmed: false
            Keycaps { keys: ["Super", "Y"] }
            belowContent: WindowLayoutTiles {
                Layout.fillWidth: true
                current: page.layoutNow
                onPicked: id => page.setLayout(id)
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("General")
        SettingsSwitchRow {
            title: Translation.tr("Hot corner")
            subtitle: Translation.tr("Push the pointer into a corner of the screen to open an overview.")
            checked: page.hs.hotCorner.corner.length > 0
            onToggled: v => page.hs.setHotCorner(v ? "top-left" : "", page.hs.hotCorner.action || "mission")
        }
        SettingsRow {
            visible: page.hs.hotCorner.corner.length > 0
            title: Translation.tr("Corner")
            SettingsComboBox {
                implicitWidth: 180
                options: [
                    { label: Translation.tr("Top left"), value: "top-left" }, { label: Translation.tr("Top right"), value: "top-right" },
                    { label: Translation.tr("Bottom left"), value: "bottom-left" }, { label: Translation.tr("Bottom right"), value: "bottom-right" }
                ]
                current: page.hs.hotCorner.corner
                onSelected: v => page.hs.setHotCorner(v, page.hs.hotCorner.action)
            }
        }
        SettingsRow {
            visible: page.hs.hotCorner.corner.length > 0
            title: Translation.tr("Action")
            SettingsComboBox {
                implicitWidth: 180
                options: [
                    { label: Translation.tr("Mission Control"), value: "mission" },
                    { label: Translation.tr("Spotlight"), value: "spotlight" }, { label: Translation.tr("Notifications"), value: "notifications" }
                ]
                current: page.hs.hotCorner.action
                onSelected: v => page.hs.setHotCorner(page.hs.hotCorner.corner, v)
            }
        }
        SettingsRow {
            title: Translation.tr("Snap windows")
            subtitle: Translation.tr("Drag a window to the left or right edge for half the screen, to a corner for a quarter, to the middle of the top edge to choose a layout.")
            dimmed: false // says how it is; nothing to switch
            Keycaps { keys: ["Super", "Z"] }
        }
    }

    SettingsGroup {
        title: Translation.tr("Windows")
        SettingsSwitchRow {
            title: Translation.tr("Focus follows the pointer")
            subtitle: Translation.tr("The window under the pointer becomes active without clicking.")
            checked: page.hs.value("input.follow_mouse", 1) === 1
            onToggled: v => page.hs.set("input.follow_mouse", v ? 1 : 2)
        }
        SettingsSwitchRow {
            title: Translation.tr("Resize from window edges")
            subtitle: Translation.tr("Drag any edge or corner of a window to resize it.")
            checked: page.hs.value("general.resize_on_border", true)
            onToggled: v => page.hs.set("general.resize_on_border", v)
        }
        SettingsSwitchRow {
            title: Translation.tr("Dim inactive windows")
            subtitle: Translation.tr("Makes the active window stand out.")
            checked: page.hs.value("decoration.dim_inactive", true)
            onToggled: v => page.hs.set("decoration.dim_inactive", v)
        }
    }

    SettingsGroup {
        title: Translation.tr("After a restart")
        SettingsSwitchRow {
            title: Translation.tr("Reopen windows after a restart")
            subtitle: Translation.tr("Opens the apps you had open again, on the same desktops, in the same places, maximised, minimised or in full screen as they were. What was open inside them comes back only if the app remembers it. Terminals and games stay closed.")
            checked: page.reopen
            onToggled: v => page.setReopen(v)
        }
    }

    SettingsGroup {
        title: Translation.tr("Desktops")
        SettingsRow { // one control (Top bar > Workspaces shown); this links to it
            title: Translation.tr("Desktops shown in the top bar")
            subtitle: Translation.tr("%1, set in Top bar").arg(Config.options.bar.workspaces.shown)
            clickable: true
            showChevron: true
            onClicked: page.hs.navigateTo("Top bar")
        }
        SettingsSwitchRow {
            title: Translation.tr("Go back with the same shortcut")
            subtitle: Translation.tr("Pressing the shortcut of the desktop you're on returns to the previous one.")
            checked: !!page.hs.value("binds.workspace_back_and_forth", false)
            onToggled: v => page.hs.set("binds.workspace_back_and_forth", v)
        }
        SettingsRow {
            title: Translation.tr("New desktops")
            subtitle: Translation.tr("New desktops are created as you need them and removed when empty.")
            dimmed: false // says how it is; nothing to switch
            StyledText {
                text: Translation.tr("Dynamic")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("App switching")
        SettingsRow {
            title: Translation.tr("Switch between windows")
            Keycaps { keys: ["Alt", "Tab"] }
        }
        SettingsSwitchRow {
            title: Translation.tr("Only windows of this desktop")
            subtitle: Translation.tr("Alt+Tab leaves out windows on other desktops.")
            checked: Config.options.windows.switcherCurrentDesktop
            onToggled: v => Config.options.windows.switcherCurrentDesktop = v
        }
    }
}
