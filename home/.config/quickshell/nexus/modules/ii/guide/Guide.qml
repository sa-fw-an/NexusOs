import qs
import qs.services
import qs.services.dashboard
import qs.modules.common
import qs.modules.common.panelmotion
import qs.modules.ii.background.widgets
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "actions.js" as Actions

/**
 * The guide book (SUPER + H, `qs -c nexus ipc call guide toggle|open|close|page NAME`): what everything does and every
 * shortcut. The words are ~/.config/nexusos/GUIDE.md, the same file as the guide on GitHub; the keys in it are replaced
 * by those in force (guide.js). The window is made at the first use and kept; hidden, nothing runs in it.
 */
Scope {
    id: root
    property bool wanted: false
    property bool built: false
    property bool ready: false
    property var binds: null
    property string bindsText: ""
    property string screenName: ""
    property string pageName: "" // to turn to, once the text is there
    property string chosen: ""   // what a button asked for; done when the book has gone

    function open() {
        if (GlobalStates.screenLocked || root.wanted) return;
        root.screenName = ActiveScreen.name;
        root.chosen = "";
        Dashboard.hide();
        for (const p of ["sidebarLeftOpen", "sidebarRightOpen", "mediaControlsOpen", "overlayOpen", "sessionOpen", "setupSwitcherOpen", "wallpaperSelectorOpen"])
            if (GlobalStates[p]) GlobalStates[p] = false;
        if (GlobalStates.cheatsheetOpen) Hyprland.dispatch('hl.dsp.global("quickshell:cheatsheetClose")');
        root.wanted = true;
        reader.running = true;
        if (root.built) file.reload(); // an update may have brought another text
    }
    function close() { root.wanted = false; }
    function toggle() { if (root.wanted) root.close(); else root.open(); }

    function run(name: string) {
        const a = Object.prototype.hasOwnProperty.call(Actions.LIST, name) ? Actions.LIST[name] : null;
        if (!a) return;
        if (a.shortcut) Hyprland.dispatch(`hl.dsp.global("${a.shortcut}")`);
        else if (a.event) Hyprland.dispatch(`hl.dsp.event("${a.event}")`);
        else if (a.tab) Dashboard.show(ActiveScreen.name, a.tab);
        else if (a.store) WidgetRegistry.openStore(ActiveScreen.name);
        else if (a.page !== undefined) GlobalStates.settingsRequested(a.page);
        else if (a.type) Quickshell.execDetached(["qs", "-c", "spotlight", "ipc", "call", "spotlight", "type", a.type]);
    }

    Connections {
        target: GlobalStates
        enabled: root.wanted
        function onScreenLockedChanged() { if (GlobalStates.screenLocked) { root.chosen = ""; root.close(); } }
        function onSessionOpenChanged() { if (GlobalStates.sessionOpen) root.close(); }
        function onCheatsheetOpenChanged() { if (GlobalStates.cheatsheetOpen) root.close(); }
        function onOverlayOpenChanged() { if (GlobalStates.overlayOpen) root.close(); }
        function onSidebarLeftOpenChanged() { if (GlobalStates.sidebarLeftOpen) root.close(); }
        function onSidebarRightOpenChanged() { if (GlobalStates.sidebarRightOpen) root.close(); }
        function onMediaControlsOpenChanged() { if (GlobalStates.mediaControlsOpen) root.close(); }
        function onSetupSwitcherOpenChanged() { if (GlobalStates.setupSwitcherOpen) root.close(); }
        function onWallpaperSelectorOpenChanged() { if (GlobalStates.wallpaperSelectorOpen) root.close(); }
    }
    GivesWay { active: root.wanted; onAsked: root.close() }
    Connections {
        target: Dashboard
        enabled: root.wanted
        function onOpenChanged() { if (Dashboard.open) root.close(); }
    }

    Process { // at every opening: a shortcut may have been changed since
        id: reader
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector { id: said }
        onExited: code => {
            if (code !== 0) { root.binds = null; root.bindsText = ""; }
            else if (said.text !== root.bindsText) {
                try { root.binds = JSON.parse(said.text); root.bindsText = said.text; } catch (e) { root.binds = null; root.bindsText = ""; }
            }
            root.built = true;
        }
    }
    FileView {
        id: file
        property bool failed: false
        path: root.built ? `${Quickshell.env("HOME")}/.config/nexusos/GUIDE.md` : ""
        watchChanges: root.wanted
        printErrors: false
        blockLoading: true
        onFileChanged: reload()
        onLoaded: failed = false
        onLoadFailed: failed = true
    }

    LazyLoader {
        activeAsync: root.built
        onItemChanged: root.ready = true

        component: PanelWindow {
            id: win
            visible: motion.mapped
            // of the screen: a hidden window has another size
            readonly property real sw: win.screen?.width ?? 1920
            readonly property real sh: win.screen?.height ?? 1080
            screen: Quickshell.screens.find(s => s.name === root.screenName) ?? ActiveScreen.screen
            anchors { top: true; bottom: true; left: true; right: true }
            exclusiveZone: 0
            color: "transparent"
            WlrLayershell.namespace: "quickshell:guide"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.wanted ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            mask: root.wanted ? null : nothing
            Region { id: nothing }

            function turn() {
                if (root.pageName === "") return;
                book.page(root.pageName);
                root.pageName = "";
            }
            PanelMotion {
                id: motion
                wanted: root.wanted && root.ready
                onClosed: {
                    const name = root.chosen;
                    root.chosen = "";
                    if (name !== "") root.run(name); // the place stays open for coming back
                    else book.reset();
                }
            }
            Connections {
                target: root
                function onWantedChanged() { if (root.wanted) { book.start(); win.turn(); } }
                function onPageNameChanged() { if (root.wanted) win.turn(); }
            }
            Component.onCompleted: { book.start(); win.turn(); }

            Rectangle {
                anchors.fill: parent
                color: Appearance.m3colors.m3scrim
                opacity: 0.35 * motion.fade
                MouseArea { anchors.fill: parent; onClicked: root.close() }
            }
            Rectangle {
                // between the bar and the dock
                readonly property real above: Appearance.sizes.barHeight + 8
                readonly property real below: (Config.options?.dock?.height ?? 60) + 32
                anchors.centerIn: parent
                anchors.verticalCenterOffset: (above - below) / 2
                width: Math.min(win.sw - 48, Appearance.room(1040))
                height: Math.min(win.sh - above - below - 24, Appearance.room(800))
                opacity: motion.fade
                transform: Translate { y: 16 * motion.shift }
                radius: Appearance.rounding.windowRounding
                color: Appearance.m3colors.m3surfaceContainerLow
                border.width: 1
                border.color: Appearance.colors.colCardBorder
                MouseArea { anchors.fill: parent }

                GuideContent {
                    id: book
                    anchors.fill: parent
                    text: file.text()
                    missing: file.failed
                    binds: root.binds
                    onCloseRequested: root.close()
                    onTried: name => { root.chosen = name; root.close(); }
                }
            }
        }
    }

    IpcHandler {
        target: "guide"
        function toggle(): void { root.toggle(); }
        function open(): void { root.open(); }
        function close(): void { root.close(); }
        function page(name: string): void { if (GlobalStates.screenLocked) return; root.pageName = name; root.open(); }
    }
    GlobalShortcut {
        name: "guideToggle"
        description: "Opens or closes the guide book"
        onPressed: root.toggle()
    }
}
