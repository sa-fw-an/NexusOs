pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Hyprland
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Gestures")
    Component.onCompleted: HyprSettings.refreshLive() // a mouse or keyboard plugged in since
    Component.onDestruction: if (page.trying) HyprSettings.tryGestures(false)

    readonly property var hs: HyprSettings
    readonly property var g: hs.gestures
    property int fingers: 4
    property string mod: ""                  // "" or "super+"

    readonly property var actionNames: ({
        none: Translation.tr("Nothing"),
        desktop: Translation.tr("Change desktop"),
        mission: Translation.tr("Mission Control"),
        appwindows: Translation.tr("App windows"),
        showdesktop: Translation.tr("Show desktop"),
        apps: Translation.tr("All apps"),
        search: Translation.tr("Search"),
        dashboard: Translation.tr("Dashboard"),
        notifications: Translation.tr("Notifications"),
        window_next: Translation.tr("Next window"),
        window_prev: Translation.tr("Previous window"),
        minimise: Translation.tr("Minimize window"),
        maximise: Translation.tr("Maximize window"),
        fullscreen: Translation.tr("Full screen"),
        close: Translation.tr("Close window (long swipe)"),
        back: Translation.tr("Back"),
        forward: Translation.tr("Forward"),
        volume: Translation.tr("Volume"),
        brightness: Translation.tr("Brightness"),
        play: Translation.tr("Play or pause"),
        next: Translation.tr("Next track"),
        previous: Translation.tr("Previous track"),
        mute: Translation.tr("Mute"),
        screenshot: Translation.tr("Screenshot of an area"),
        screenshot_full: Translation.tr("Screenshot of the screen"),
        zoom_in: Translation.tr("Zoom the screen in"),
        zoom_out: Translation.tr("Zoom the screen out"),
        cmd: Translation.tr("Own command")
    })
    readonly property var swipeActions: Object.keys(actionNames)
    // these need a direction to follow, or a long way as protection
    readonly property var pressActions: swipeActions.filter(a => !["desktop", "volume", "brightness", "close"].includes(a))
    function choices(ids) { return ids.map(a => ({ label: page.actionNames[a], value: a })); }

    readonly property var rows: [
        { dir: "left", title: Translation.tr("Swipe left") },
        { dir: "right", title: Translation.tr("Swipe right") },
        { dir: "up", title: Translation.tr("Swipe up") },
        { dir: "down", title: Translation.tr("Swipe down") },
        { dir: "in", title: Translation.tr("Pinch together") },
        { dir: "out", title: Translation.tr("Spread apart") }
    ]

    function slot(dir) { return `${page.mod}${page.fingers}:${dir}`; }
    function setSlot(key, action) {
        const slots = Object.assign({}, page.g.slots);
        slots[key] = action;
        page.hs.setGestures({ slots: slots });
    }
    function saveTyped() { page.Window.activeFocusItem?.editingFinished?.(); } // the rows change to other gestures: a command being typed is kept first
    function setCommand(key, cmd) {
        const cmds = Object.assign({}, page.g.cmds);
        if (cmd) cmds[key] = cmd;
        else delete cmds[key];
        page.hs.setGestures({ cmds: cmds });
    }

    // ---- ready-made sets
    readonly property var presets: ({
        mac: { slots: page.hs.gestureDefaults.slots },
        windows: {
            slots: {
                "3:left": "window_next", "3:right": "window_prev", "3:up": "mission", "3:down": "showdesktop",
                "4:left": "desktop", "4:right": "desktop", "4:up": "mission", "4:down": "showdesktop"
            }
        },
        gnome: {
            slots: {
                "3:left": "desktop", "3:right": "desktop", "3:up": "mission", "3:down": "mission",
                "4:left": "desktop", "4:right": "desktop", "4:up": "mission", "4:down": "mission"
            }
        }
    })
    function sameSlots(a, b) {
        const used = s => Object.keys(s).filter(k => s[k] !== "none").sort().map(k => `${k}=${s[k]}`).join();
        return used(a) === used(b);
    }
    readonly property string preset: Object.keys(presets).find(p => page.sameSlots(presets[p].slots, page.g.slots)) ?? ""

    // ---- what this touchpad can tell apart (kernel key bits: BTN_TOOL_TRIPLETAP 0x14e, BTN_TOOL_QUADTAP 0x14f)
    FileView {
        id: inputDevices
        path: "/proc/bus/input/devices"
        blockLoading: true
    }
    readonly property int maxFingers: {
        let best = 0;
        for (const block of inputDevices.text().split("\n\n")) {
            if (!/^N: Name=.*(touchpad|trackpad)/im.test(block)) continue;
            const words = (block.match(/^B: KEY=(.*)$/m)?.[1] ?? "").trim().split(/\s+/);
            const bits = parseInt((words[words.length - 6] ?? "0").slice(-4), 16);
            best = Math.max(best, bits & 0x8000 ? 4 : bits & 0x4000 ? 3 : 2);
        }
        return best || 4; // not known: do not claim a limit
    }

    // ---- gestures that get in each other's way
    readonly property string conflict: {
        const s = page.g.slots, out = [];
        for (const f of [3, 4]) {
            for (const m of ["", "super+"]) {
                const any = s[`${m}${f}:any`];
                if (any && any !== "none" && ["left", "right", "up", "down"].some(d => (s[`${m}${f}:${d}`] ?? "none") !== "none"))
                    out.push(Translation.tr("%1 fingers move or resize a window, so their four swipes do nothing.").arg(f));
            }
        }
        const drag = page.hs.value("input.touchpad.drag_3fg", 0);
        const three = Object.keys(s).some(k => k.startsWith("3:") && !/:(in|out)$/.test(k) && s[k] !== "none");
        if (drag === 1 && three) out.push(Translation.tr("Dragging with 3 fingers is on in Touchpad: 3-finger swipes drag instead."));
        if (drag === 2 && Object.keys(s).some(k => k.startsWith("4:") && !/:(in|out)$/.test(k) && s[k] !== "none"))
            out.push(Translation.tr("Dragging with 4 fingers is on in Touchpad: 4-finger swipes drag instead."));
        return out.join(" ");
    }

    // ---- try it here
    property bool trying: false
    property string tried: ""
    function startTrying(on) {
        page.trying = on;
        page.tried = "";
        page.hs.tryGestures(on);
    }
    Timer { // Hyprland ends it by itself after 20 s, so that a closed window never leaves the gestures off
        interval: 10000
        repeat: true
        running: page.trying && page.onScreen
        onTriggered: page.hs.tryGestures(true)
    }
    onOnScreenChanged: if (!page.onScreen && page.trying) page.startTrying(false)
    Connections {
        target: Hyprland
        enabled: page.trying
        function onRawEvent(ev) {
            const m = ev.name === "custom" ? ev.data.match(/^nxg:(super\+)?(\d):(\w+)\|([01])$/) : null;
            if (!m) return;
            const what = page.rows.find(r => r.dir === m[3])?.title ?? m[3];
            const action = page.g.slots[`${m[1] ?? ""}${m[2]}:${m[3]}`] ?? "none";
            page.tried = `${m[1] ? "Super + " : ""}${Translation.tr("%1 fingers").arg(m[2])}, ${what.toLowerCase()}: `
                + (m[4] === "1" ? page.actionNames[action] : Translation.tr("too short or taken back"));
        }
    }

    SettingsGroup {
        visible: !page.hs.hasTouchpad
        SettingsRow {
            title: Translation.tr("No touchpad found")
            subtitle: Translation.tr("Gestures need a touchpad.")
        }
    }

    SettingsGroup {
        title: Translation.tr("Touchpad gestures")
        visible: page.hs.hasTouchpad
        SettingsRow {
            title: Translation.tr("Ready-made set")
            subtitle: page.preset ? "" : Translation.tr("You have your own set. Choosing one replaces it.")
            SettingsSegmented {
                options: [
                    { label: Translation.tr("Like a Mac"), value: "mac" },
                    { label: Translation.tr("Like Windows"), value: "windows" },
                    { label: Translation.tr("Like GNOME"), value: "gnome" }
                ]
                currentValue: page.preset
                onSelected: v => page.hs.setGestures(page.presets[v])
            }
        }
        SettingsRow {
            title: page.trying ? (page.tried || Translation.tr("Make a gesture now")) : Translation.tr("Try it here")
            subtitle: page.trying ? Translation.tr("Gestures only say what was recognised until you press Done.")
                                  : Translation.tr("See what the touchpad recognises, without doing it.")
            SettingsButton {
                label: page.trying ? Translation.tr("Done") : Translation.tr("Try")
                onClicked: page.startTrying(!page.trying)
            }
        }
        SettingsRow {
            visible: page.conflict.length > 0
            icon: "warning"
            title: Translation.tr("Some gestures get in each other's way")
            subtitle: page.conflict
        }
        SettingsRow {
            title: Translation.tr("Fingers")
            subtitle: page.fingers > page.maxFingers ? Translation.tr("This touchpad cannot tell %1 fingers apart.").arg(page.fingers) : ""
            SettingsSegmented {
                options: [
                    { label: Translation.tr("3 fingers"), value: 3 },
                    { label: Translation.tr("4 fingers"), value: 4 }
                ]
                currentValue: page.fingers
                onSelected: v => { page.saveTyped(); page.fingers = v; }
            }
            SettingsSegmented {
                options: [
                    { label: Translation.tr("No key"), value: "" },
                    { label: Translation.tr("With Super"), value: "super+" }
                ]
                currentValue: page.mod
                onSelected: v => { page.saveTyped(); page.mod = v; }
            }
        }
        SettingsRow {
            title: Translation.tr("All directions")
            subtitle: Translation.tr("All four together can also move or resize the window under the fingers.")
            SettingsComboBox {
                options: [
                    { label: Translation.tr("Separate swipes"), value: "none" },
                    { label: Translation.tr("Move window"), value: "move" },
                    { label: Translation.tr("Resize window"), value: "resize" }
                ]
                current: page.g.slots[page.slot("any")] ?? "none"
                onSelected: v => page.setSlot(page.slot("any"), v)
            }
        }
        Repeater {
            model: page.rows
            SettingsRow {
                id: row
                required property var modelData
                readonly property string key: page.slot(modelData.dir)
                readonly property string action: page.g.slots[key] ?? "none"
                readonly property bool swipe: ["left", "right", "up", "down"].includes(modelData.dir)
                title: modelData.title
                enabled: !row.swipe || ["none", undefined].includes(page.g.slots[page.slot("any")])
                showBelow: row.action === "cmd"
                SettingsComboBox {
                    options: page.choices(row.swipe ? page.swipeActions : page.pressActions)
                    current: row.action
                    onSelected: v => page.setSlot(row.key, v)
                }
                belowContent: SettingsTextField {
                    Layout.fillWidth: true
                    placeholderText: Translation.tr("Command to run")
                    text: page.g.cmds[row.key] ?? ""
                    onEditingFinished: page.setCommand(row.key, text.trim())
                }
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Changing desktops")
        description: Translation.tr("Desktops and full-screen apps lie side by side, as in Mission Control.")
        visible: page.hs.hasTouchpad
        SettingsSwitchRow {
            title: Translation.tr("New desktop at the end")
            subtitle: Translation.tr("Swiping on from the last desktop opens an empty one. Off: the swipe stops there.")
            checked: page.g.ends !== "stop"
            onToggled: v => page.hs.setGestures({ ends: v ? "new" : "stop" })
        }
        SettingsSwitchRow {
            title: Translation.tr("Follow the fingers")
            subtitle: Translation.tr("Off: the desktop changes once the swipe is finished.")
            checked: page.g.follow
            onToggled: v => page.hs.setGestures({ follow: v })
        }
        SettingsSwitchRow {
            title: Translation.tr("Natural direction")
            subtitle: Translation.tr("Desktops move the way your fingers move.")
            checked: page.g.invert
            onToggled: v => page.hs.setGestures({ invert: v })
        }
        SettingsSliderRow {
            title: Translation.tr("Swipe distance")
            subtitle: Translation.tr("How far the fingers go for a whole desktop. Shorter is more sensitive, for every gesture.")
            from: 200; to: 900; stepSize: 50; defaultValue: 450
            fromLabel: Translation.tr("Short"); toLabel: Translation.tr("Long")
            formatValue: v => `${Math.round(v / 10)} mm`
            value: page.g.distance
            onMoved: v => page.hs.setGestures({ distance: Math.round(v) })
        }
        SettingsSliderRow {
            title: Translation.tr("Quick flicks")
            subtitle: Translation.tr("How easily a short, fast swipe changes the desktop.")
            from: 0; to: 1; stepSize: 0.1; defaultValue: 0.5
            fromLabel: Translation.tr("Firm"); toLabel: Translation.tr("Light")
            formatValue: v => `${Math.round(v * 100)} %`
            value: page.g.flick
            onMoved: v => page.hs.setGestures({ flick: Math.round(v * 10) / 10 })
        }
        SettingsRow {
            title: Translation.tr("Put everything back")
            subtitle: Translation.tr("All gestures and values as they came.")
            SettingsButton {
                label: Translation.tr("Reset")
                enabled: JSON.stringify(page.g) !== JSON.stringify(page.hs.gestureDefaults)
                onClicked: confirmReset.open() // own commands can't be brought back
            }
        }
    }

    SettingsDialog {
        id: confirmReset
        title: Translation.tr("Reset all gestures?")
        description: Translation.tr("Every gesture and value goes back to its default, and your own commands are removed.")
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: confirmReset.close() },
            SettingsButton {
                label: Translation.tr("Reset")
                destructive: true
                onClicked: {
                    page.hs.resetGestures();
                    confirmReset.close();
                }
            }
        ]
    }

    SettingsGroup {
        title: Translation.tr("What the touchpad leaves out")
        visible: page.hs.hasTouchpad
        SettingsRow {
            title: Translation.tr("Two fingers")
            subtitle: Translation.tr("Scrolling, pinching and going back and forward belong to the app under the pointer. Linux does not report a swipe that starts at the edge, so there is none for notifications.")
        }
        SettingsRow {
            title: Translation.tr("Taps")
            subtitle: Translation.tr("A 3-finger tap is the middle mouse button, see Touchpad. A tap with 4 fingers is not reported.")
        }
    }

    SettingsGroup {
        title: Translation.tr("Keyboard alternatives")
        SettingsRow {
            title: Translation.tr("Mission Control")
            Keycaps { keys: ["Super", "Tab"] }
        }
        SettingsRow {
            title: Translation.tr("Switch windows")
            Keycaps { keys: ["Alt", "Tab"] }
        }
        SettingsRow {
            title: Translation.tr("Previous or next desktop")
            Keycaps { keys: ["Super", "Ctrl", "← →"] }
        }
    }
}
