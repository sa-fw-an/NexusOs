//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
// NexusOS stand-in lock screen: on screen only when the shell cannot draw its own (it died, hangs or is still loading).
// ~/.local/bin/nexus-lock starts and ends it. On purpose it shares no file with the shell, so what breaks the shell does
// not break this. It opens the session after the right password and in no other way: no IPC call, file or signal does it.
// Pattern: Quickshell's lockscreen example (quickshell-examples/lockscreen).
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam

ShellRoot {
    id: root
    settings.watchFiles: false

    property string text: ""
    property bool checking: false
    property string sent: ""       // being checked; what is typed meanwhile is the next entry
    property var queue: []         // entries finished with Enter meanwhile, in the order they were typed
    property bool opened: false
    property string note: ""
    property bool drawn: false
    property double drawnAt: 0
    onDrawnChanged: drawnAt = Date.now()
    property bool incomplete: false // the first letters may have gone to the lock screen that died: no wrong try from that
    readonly property string home: Quickshell.env("HOME")
    property color back: "#181818"
    property color front: "#e6e6e6"
    property color accent: "#a0a0a0"
    property color bad: "#ffb4ab"
    property string wallpaper: ""

    function answer() {
        if (root.text.length === 0 || root.opened) return; // (an empty try would count as a wrong one)
        if (root.incomplete) { root.incomplete = false; root.text = ""; root.note = "Type the password again"; return; }
        const entry = root.text;
        root.text = "";
        if (root.checking) root.queue = [...root.queue, entry]; else root.check(entry);
    }
    function next(locked) { // an account that is locked is not asked: only waiting helps
        const entry = root.queue[0] ?? "";
        root.queue = locked ? [] : root.queue.slice(1);
        if (entry !== "" && !locked) root.check(entry);
    }
    function check(entry) {
        root.checking = true;
        root.note = "";
        pam.said = "";
        root.sent = entry;
        if (!pam.start()) { root.checking = false; root.sent = ""; root.note = "Password check does not start"; }
    }

    PamContext {
        id: pam
        property string said: ""
        onPamMessage: {
            if (responseRequired) respond(root.sent);
            else if (message) said += message + " ";
        }
        onCompleted: result => {
            root.checking = false;
            root.sent = "";
            if (result === PamResult.Success) { root.opened = true; lock.locked = false; leave.start(); return; }
            const m = pam.said.match(/(\d+)\s+minutes?\s+left/);
            root.note = /locked/i.test(pam.said) ? (m ? `Too many tries · wait ${m[1]} min` : "Too many tries · wait a few minutes") : "Incorrect password";
            root.next(/locked/i.test(pam.said));
        }
    }
    Timer { // a check that never answers must not leave the field dead
        running: root.checking
        interval: 30000
        onTriggered: { pam.abort(); root.checking = false; root.sent = ""; root.queue = []; root.note = "No answer, try again"; }
    }
    Timer { id: leave; interval: 300; onTriggered: Qt.quit() } // the unlock request must reach Hyprland first

    IpcHandler {
        target: "lock"
        function state(): string { return root.opened ? "open" : lock.secure && root.drawn ? "secure" : "holding"; }
    }

    FileView {
        path: `${root.home}/.config/nexusos/config.json`
        blockLoading: true
        printErrors: false
        Component.onCompleted: {
            try {
                const bg = JSON.parse(text()).background;
                const p = bg.wallpaperPath ?? "";
                root.wallpaper = /\.(mp4|webm|mkv|avi|mov)$/i.test(p) ? (bg.thumbnailPath ?? "") : p;
            } catch (e) {}
        }
    }
    FileView { // the wallpaper's colours, as the shell has them
        path: `${root.home}/.local/state/quickshell/user/generated/colors.json`
        blockLoading: true
        printErrors: false
        Component.onCompleted: {
            try {
                const c = JSON.parse(text());
                if (c.background) root.back = c.background;
                if (c.on_background) root.front = c.on_background;
                if (c.primary) root.accent = c.primary;
                if (c.error) root.bad = c.error;
            } catch (e) {}
        }
    }

    FileView { // written before the lock is asked for, so nexus-lock knows after ending this program whether it held one
        id: mark
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/nexus-lock.standin`
        blockWrites: true
        printErrors: false
    }
    function ask() { mark.setText("asked"); lock.locked = true; }
    Component.onCompleted: if (Quickshell.env("NEXUS_LOCK_FRESH") !== "open") root.ask()

    // Started because a lock did not come: if it has come meanwhile, this one must not push it aside.
    Process {
        running: Quickshell.env("NEXUS_LOCK_FRESH") === "open"
        command: ["hyprctl", "-j", "locked"]
        stdout: StdioCollector { id: now }
        onExited: if (/true/.test(now.text)) Qt.quit(); else root.ask()
    }
    WlSessionLock {
        id: lock

        WlSessionLockSurface {
            id: surface
            color: root.back
            Item {
                id: stage
                anchors.fill: parent
                Connections { target: stage.Window.window; function onFrameSwapped() { root.drawn = true; } }
                Image {
                    id: picture
                    autoTransform: true // a photo held upright, as on the desktop
                    anchors.fill: parent
                    source: root.wallpaper.startsWith("/") ? "file://" + root.wallpaper.split("/").map(encodeURIComponent).join("/") : root.wallpaper
                    sourceSize: Qt.size(480, 270)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: false
                }
                MultiEffect {
                    anchors.fill: parent
                    source: picture
                    visible: picture.status === Image.Ready
                    blurEnabled: true
                    blur: 1
                    blurMax: 48
                }
                Rectangle { anchors.fill: parent; color: root.back; opacity: picture.status === Image.Ready ? 0.45 : 1 }
            }
            SystemClock { id: clock; precision: SystemClock.Minutes }
            // its own timer stands still while the computer sleeps: the old time would stay for up to a minute after waking
            Timer { interval: 2000; repeat: true; running: true; onTriggered: if (new Date().getMinutes() !== clock.date.getMinutes()) { clock.enabled = false; clock.enabled = true; } }
            Column {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -60
                spacing: 6
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.locale().toString(clock.date, Qt.locale().timeFormat(Locale.ShortFormat))
                    color: root.front
                    font { family: "Google Sans Flex"; pixelSize: 84; weight: Font.DemiBold }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.locale().toString(clock.date, "dddd, d MMMM")
                    color: root.front
                    opacity: 0.8
                    font { family: "Google Sans Flex"; pixelSize: 20 }
                }
            }
            Rectangle {
                id: field
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 56 }
                width: 300
                height: 48
                radius: 12
                color: root.back
                border { width: 1; color: root.note !== "" ? root.bad : root.accent }
                clip: true
                Text {
                    anchors.centerIn: parent
                    visible: root.text.length === 0
                    text: root.checking ? "Checking" : root.note !== "" ? root.note : "Enter password"
                    color: root.note !== "" ? root.bad : root.front
                    opacity: root.note !== "" ? 1 : 0.7
                    font { family: "Google Sans Flex"; pixelSize: 15 }
                }
                Row {
                    anchors.centerIn: parent
                    spacing: 6
                    Repeater {
                        model: Math.min(root.text.length, 18)
                        Rectangle { width: 9; height: 9; radius: 5; color: root.front }
                    }
                }
            }
            TextInput { // the keys come here; what is shown is drawn above
                id: input
                anchors.fill: parent
                opacity: 0
                focus: true
                enabled: !root.opened
                echoMode: TextInput.NoEcho
                inputMethodHints: Qt.ImhSensitiveData
                Component.onCompleted: { forceActiveFocus(); text = root.text; }
                onTextChanged: {
                    if (root.text.length === 0 && text.length > 0) root.incomplete = Date.now() - root.drawnAt < 3000;
                    root.text = text; if (text.length > 0) root.note = ""; forget.restart(); }
                onAccepted: root.answer()
                Keys.onEscapePressed: clear()
                Connections {
                    target: root
                    function onTextChanged() { if (input.text !== root.text) input.text = root.text; }
                }
            }
        }
    }
    Timer { id: forget; interval: 15000; onTriggered: if (!root.checking) root.text = "" }
}
