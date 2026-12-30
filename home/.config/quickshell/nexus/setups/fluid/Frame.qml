pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.services.core
import qs.services.dashboard
import qs.services.island
import qs.services.lockkeys
import qs.services.media
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "."

// The frame around every screen, with the bar in its left side. The dashboard, the volume and brightness sliders, the
// notifications, the media controls and the power buttons flow out of it (FrameWindow.qml), so their state is here too.
Scope {
    id: root

    // ---- dashboard. "home" is this setup's first page; the shared "overview" (tiles, notifications) is its Controls page.
    readonly property list<string> all: ["home", "overview", "media", "performance", "clipboard", "system", "kanban", "pins", "wallpapers", "weather"]
    // the chosen ones (Settings > Top bar), and one that something else opened, until the dashboard closes
    property string extra: ""
    function keepExtra(): void { if (Dashboard.open && !root.chosen.includes(Dashboard.tab)) root.extra = Dashboard.tab; }
    readonly property var chosen: root.all.filter(p => !Dashboard.tabs.includes(p) || Dashboard.chosen.includes(p))
    readonly property var pages: root.all.filter(p => root.chosen.includes(p) || p === root.extra || p === Dashboard.tab)
    property bool dashByHover: false // opened from the edge: it goes when the pointer leaves
    Connections { target: Dashboard; function onOpenChanged() { if (!Dashboard.open) { root.dashByHover = false; root.extra = ""; } else root.keepExtra(); } function onTabChanged() { root.keepExtra(); } }
    Component.onCompleted: {
        Dashboard.setupTabs = root.all.filter(p => !Dashboard.tabs.includes(p));
        if (!Dashboard.open) Dashboard.tab = "home";
        Qt.callLater(() => { root.answering = true; });
        GlobalStates.osdVolumeOpen = false; // the OSD that would have closed it is gone
        MediaIsland.hide();
        MediaIsland.closed();
    }
    property bool answering: false // the usual panels answer these IPC targets until they are gone
    Component.onDestruction: {
        Dashboard.setupTabs = [];
        if (!Dashboard.tabs.includes(Dashboard.tab)) Dashboard.tab = "overview";
        Dashboard.closed(); // on its way in: nobody else tells
        GlobalStates.osdVolumeOpen = false;
    }
    function toggleDash(name: string, page: string): void {
        if (Dashboard.open && Dashboard.screenName === name && Dashboard.tab === page) { Dashboard.hide(); return; }
        root.dashByHover = false;
        Dashboard.tab = page;
        Dashboard.show(name);
    }

    // ---- power buttons: the screen they are open on
    property string sessionScreen: ""
    Connections { target: GlobalStates; function onScreenLockedChanged() { if (GlobalStates.screenLocked) root.sessionScreen = ""; } }
    Connections { target: Screens; function onScreensChanged() { if (root.sessionScreen !== "" && !Screens.has(root.sessionScreen)) root.sessionScreen = ""; } }

    // ---- media controls: the dashboard's Media page
    Connections {
        target: GlobalStates
        function onMediaControlsOpenChanged() {
            if (!GlobalStates.mediaControlsOpen) return;
            GlobalStates.mediaControlsOpen = false;
            root.toggleDash(ActiveScreen.name, "media");
        }
    }
    Connections { // and for the media card of the usual bar
        target: MediaIsland
        function onOpenChanged() {
            if (!MediaIsland.open) return;
            const name = MediaIsland.screenName || ActiveScreen.name;
            Qt.callLater(() => { MediaIsland.hide(); MediaIsland.closed(); root.toggleDash(name, "media"); });
        }
    }
    IpcHandler {
        target: "mediaControls"
        enabled: root.answering
        function toggle(): void { root.toggleDash(ActiveScreen.name, "media"); }
        function open(): void { if (!(Dashboard.open && Dashboard.tab === "media")) root.toggleDash(ActiveScreen.name, "media"); }
        function close(): void { if (Dashboard.tab === "media") Dashboard.hide(); }
    }
    GlobalShortcut { name: "mediaControlsToggle"; description: "Toggles media controls on press"; onPressed: root.toggleDash(ActiveScreen.name, "media") }
    GlobalShortcut { name: "mediaControlsOpen"; description: "Opens media controls on press"; onPressed: if (!(Dashboard.open && Dashboard.tab === "media")) root.toggleDash(ActiveScreen.name, "media") }
    GlobalShortcut { name: "mediaControlsClose"; description: "Closes media controls on press"; onPressed: if (Dashboard.tab === "media") Dashboard.hide() }

    // ---- bar
    IpcHandler {
        target: "bar"
        enabled: root.answering
        function toggle(): void { GlobalStates.setBar(!GlobalStates.barOpen, "ipc"); }
        function close(): void { GlobalStates.setBar(false, "ipc"); }
        function open(): void { GlobalStates.setBar(true, "ipc"); }
        function state(): string {
            return JSON.stringify({ open: GlobalStates.barOpen, hiddenBy: GlobalStates.barHiddenBy,
                hiddenForS: GlobalStates.barHiddenAt > 0 ? Math.round((Date.now() - GlobalStates.barHiddenAt) / 1000) : 0 });
        }
    }
    GlobalShortcut { name: "barToggle"; description: "Toggles bar on press"; onPressed: GlobalStates.setBar(!GlobalStates.barOpen, "user") }
    GlobalShortcut { name: "barOpen"; description: "Opens bar on press"; onPressed: GlobalStates.setBar(true, "user") }
    GlobalShortcut { name: "barClose"; description: "Closes bar on press"; onPressed: GlobalStates.setBar(false, "user") }

    // ---- volume, brightness and the short messages (microphone, Caps Lock, keyboard layout), as in the shared OSD
    property var message: null // { icon, title, value, error, time (ms) }
    property bool settled: false // the services report their first values after a start: nothing changed yet
    Timer { running: true; interval: 3000; onTriggered: root.settled = true }
    function showOsd(message: var): void {
        root.message = message;
        GlobalStates.osdVolumeOpen = true;
        osdTimeout.restart();
    }
    function say(icon: string, title: string, value: string, time = 0): void {
        if (root.settled) root.showOsd({ icon: icon, title: title, value: value, error: false, time: time });
    }
    // turned down by the protection: that is a change too, and must not take the reason away
    function showVolume(): void { if (Audio.ready && !(GlobalStates.osdVolumeOpen && root.message?.error)) root.showOsd(null); }
    function keepOsd(): void { osdTimeout.restart(); }
    Timer { id: osdTimeout; interval: root.message?.time || Config.options.osd.timeout; onTriggered: GlobalStates.osdVolumeOpen = false }
    Connections { target: Brightness; function onBrightnessChanged() { root.showOsd(null); } }
    Connections {
        target: Hyprsunset
        function onGammaChangeAttempt() { root.showOsd({ icon: "brightness_3", title: Translation.tr("Gamma"), value: `${Math.round(Hyprsunset.gamma)}%`, error: false }); }
    }
    Connections {
        target: Audio.sink?.audio ?? null
        function onVolumeChanged() { root.showVolume(); }
        function onMutedChanged() { root.showVolume(); }
    }
    Connections { target: Audio; function onSinkProtectionTriggered(reason) { root.showOsd({ icon: "dangerous", title: reason, value: "", error: true }); } }
    Connections {
        target: Audio.mic
        function onMutedChanged() {
            const muted = Audio.mic?.muted ?? false;
            root.say(muted ? "mic_off" : "mic", Translation.tr("Microphone"), muted ? Translation.tr("Muted") : Translation.tr("On"));
        }
    }
    Connections { target: DynamicIsland; function onPlain(ev) { root.say(ev.icon, ev.title, ev.subtitle, ev.duration); } }
    Connections {
        target: LockKeys
        function onLockKeyChanged(kind, on) {
            const caps = kind === "capslock";
            root.say(caps ? "keyboard_capslock" : "dialpad", caps ? Translation.tr("Caps Lock") : Translation.tr("Num Lock"), on ? Translation.tr("On") : Translation.tr("Off"));
        }
    }
    Connections {
        target: HyprlandXkb
        function onCurrentLayoutNameChanged() {
            if (HyprlandXkb.layoutCodes.length > 1 && HyprlandXkb.currentLayoutName) root.say("keyboard", Translation.tr("Keyboard layout"), HyprlandXkb.currentLayoutName);
        }
    }
    IpcHandler {
        target: "osdVolume"
        enabled: root.answering
        function trigger(): void { root.showOsd(null); }
        function hide(): void { GlobalStates.osdVolumeOpen = false; }
        function toggle(): void { if (GlobalStates.osdVolumeOpen) GlobalStates.osdVolumeOpen = false; else root.showOsd(null); }
    }
    GlobalShortcut { name: "osdVolumeTrigger"; description: "Triggers volume OSD on press"; onPressed: root.showOsd(null) }
    GlobalShortcut { name: "osdVolumeHide"; description: "Hides volume OSD on press"; onPressed: GlobalStates.osdVolumeOpen = false }

    Variants {
        model: Screens.screens // also one without a bar: the panels come out of the frame
        LazyLoader {
            id: loader
            required property ShellScreen modelData
            active: !GlobalStates.screenLocked
            component: FrameWindow { frame: root; screen: loader.modelData }
        }
    }
}
