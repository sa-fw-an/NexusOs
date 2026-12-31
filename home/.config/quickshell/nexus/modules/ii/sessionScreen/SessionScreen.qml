import qs
import qs.services
import qs.services.session
import qs.modules.common.widgets.surface
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.motion
import qs.modules.common.widgets.states
import qs.modules.common.panelmotion
import qs.modules.common.shortcuts
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * NexusOS session / power menu, in the clock language: a row of big round tonal buttons that morph
 * into cookies under the pointer or keyboard focus.
 *   Lock · Log out · Sleep (when it is allowed) · Restart · Shut down · ⋯ (Restart to firmware)
 *   - Log out, Restart, Shut down, firmware ask twice: the first press arms the button (it turns red) and shows
 *     "Shut down now" and "Cancel"; a second press or that button acts; Esc, a click outside or moving away disarms.
 *     Nothing ever happens by itself. Programs with unsaved work are waited for (services/session/EndSession.qml).
 *   - ← → (and Tab) move, Enter / Space press, Esc disarms or closes. Opens on the active screen
 *     over a compositor-blurred scrim (layer rule quickshell:session).
 *   - warns when SSH / Remote Desktop sessions are connected (RemoteSessions), downloads, package manager.
 *   - preview: `qs -c nexus ipc call session preview` opens it in dry-run mode: nothing is ever run,
 *     the chosen action is only logged and shown by `session state`.
 */
Scope {
    id: root
    property string screenName: "" // where it was opened: it does not follow the pointer to another screen
    readonly property var focusedScreen: Quickshell.screens.find(s => s.name === root.screenName) ?? ActiveScreen.screen
    property bool preview: false        // dry run: never acts
    property string lastPreviewAction: ""

    readonly property var items: [
        { id: "lock", icon: "lock", label: Translation.tr("Lock"), shape: MaterialShape.Shape.Cookie9Sided },
        { id: "logout", icon: "logout", label: Translation.tr("Log out"), shape: MaterialShape.Shape.Cookie7Sided, confirm: true },
        { id: "sleep", icon: "bedtime", label: Translation.tr("Sleep"), shape: MaterialShape.Shape.Cookie6Sided, disabled: SessionWarnings.sleepOff,
          tip: SessionWarnings.sleepOff ? Translation.tr("Sleep is off: this laptop is a server") : "",
          note: SessionWarnings.sleepOff ? Translation.tr("Off while serving") : "" },
        { id: "restart", icon: "restart_alt", label: Translation.tr("Restart"), shape: MaterialShape.Shape.Cookie12Sided, confirm: true },
        { id: "shutdown", icon: "power_settings_new", label: Translation.tr("Shut down"), shape: MaterialShape.Shape.Cookie9Sided, confirm: true },
        { id: "more", icon: "more_horiz", label: Translation.tr("More"), shape: MaterialShape.Shape.Cookie4Sided }
    ]

    readonly property var mnemonics: ({ [Qt.Key_L]: "lock", [Qt.Key_E]: "logout", [Qt.Key_R]: "restart", [Qt.Key_S]: "shutdown" })

    function act(id) {
        const dry = root.preview; // read BEFORE closing: closing resets preview
        GlobalStates.sessionOpen = false;
        if (dry) {
            root.lastPreviewAction = id;
            console.info("[SessionScreen] preview: would run", id);
            return;
        }
        Session.powerAction(id);
    }

    // caelestia modules/session/Wrapper.qml: stays loaded until the exit has played. One flag, set on open and
    // cleared only by the exit's end (PanelMotion.closed); input passes through meanwhile
    property bool loaded: false
    Connections {
        target: GlobalStates
        function onSessionOpenChanged() {
            if (!GlobalStates.sessionOpen) return;
            root.screenName = ActiveScreen.name;
            root.loaded = true;
            SessionWarnings.refresh();
        }
    }
    Loader {
        id: sessionLoader
        active: root.loaded
        onActiveChanged: if (!sessionLoader.active) { root.preview = false; GlobalStates.sessionArm = ""; }

        Connections {
            target: GlobalStates
            function onScreenLockedChanged() {
                if (GlobalStates.screenLocked) { GlobalStates.sessionOpen = false; root.loaded = false; }
            }
        }

        sourceComponent: PanelWindow {
            id: sessionRoot
            visible: sessionLoader.active
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell:session" // compositor blur behind the scrim
            WlrLayershell.layer: WlrLayer.Overlay
            readonly property bool leaving: !GlobalStates.sessionOpen
            WlrLayershell.keyboardFocus: leaving ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
            mask: leaving ? passThrough : null
            Region { id: passThrough }
            color: "transparent"
            anchors { top: true; bottom: true; left: true; right: true }
            screen: root.focusedScreen
            PanelMotion {
                id: motion
                wanted: GlobalStates.sessionOpen
                onClosed: if (!GlobalStates.sessionOpen) root.loaded = false
            }
            // the item outlives the close: nothing may stay armed, and a reopen during the exit starts afresh
            onLeavingChanged: {
                if (sessionRoot.leaving) { sessionRoot.disarm(); return; }
                sessionRoot.current = 0;
                sessionRoot.moreOpen = false;
                keys.forceActiveFocus();
                sessionRoot.takeArm();
            }

            // ---- state ------------------------------------------------------------------
            property int current: 0
            property string armed: ""      // id counting down
            property bool moreOpen: false
            readonly property bool isPreview: root.preview

            function hide() { GlobalStates.sessionOpen = false; }
            function enabledAt(i) { return !(root.items[i]?.disabled ?? false); }
            function move(d) {
                let i = sessionRoot.current;
                for (let n = 0; n < root.items.length; n++) {
                    i = (i + d + root.items.length) % root.items.length;
                    if (sessionRoot.enabledAt(i)) break;
                }
                sessionRoot.current = i;
                sessionRoot.disarm();
            }
            function disarm() { sessionRoot.armed = ""; }
            function press(id) {
                if (sessionRoot.leaving) return;
                const it = root.items.find(x => x.id === id) ?? { id: id, confirm: true };
                if (it.disabled) return;
                if (id === "more") { sessionRoot.moreOpen = !sessionRoot.moreOpen; sessionRoot.disarm(); return; }
                if (it.confirm || id === "firmware") {
                    sessionRoot.armed = id; // the answer is given with the two buttons only: a second press here may be a double click
                    return;
                }
                root.act(id);
            }
            // opened from the Dashboard power row with an action pre-armed (question + warnings)
            Component.onCompleted: { sessionRoot.takeArm(); Qt.callLater(sessionRoot.focusRight); }
            // a question that is there from the start (Dashboard) has the focus on Cancel too
            function focusRight() { (sessionRoot.armed !== "" ? cancelButton : keys).forceActiveFocus(Qt.TabFocusReason); }
            function takeArm() {
                const id = GlobalStates.sessionArm;
                GlobalStates.sessionArm = "";
                const i = root.items.findIndex(x => x.id === id);
                if (i < 0) return;
                sessionRoot.current = i;
                sessionRoot.press(id);
            }
            // ---- scrim ----------------------------------------------------------------------
            Rectangle {
                id: scrim
                anchors.fill: parent
                // no compositor blur behind shell layers any more (custom/rules.lua nexus-noblur-qs), so the 35 %
                // see-through scrim left window text under the clock and labels; near-opaque like GNOME's end-session
                // dim / the macOS shutdown sheet, the desktop still shows faintly
                color: ColorUtils.transparentize(Appearance.m3colors.m3background, Appearance.m3colors.darkmode ? 0.12 : 0.1)
                opacity: motion.fade
            }
            MouseArea {
                anchors.fill: parent
                onClicked: { if (sessionRoot.armed !== "" || sessionRoot.moreOpen) { sessionRoot.disarm(); sessionRoot.moreOpen = false; } else sessionRoot.hide(); }
            }

            // ---- keyboard -------------------------------------------------------------------
            Item {
                id: keys
                focus: true
                Component.onCompleted: sessionRoot.focusRight()
                Keys.onPressed: event => {
                    if (event.isAutoRepeat) { event.accepted = true; return; } // a held key never confirms anything
                    if (sessionRoot.armed !== "") { // the question: Cancel has the focus, arrows or Tab go to the other answer
                        if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) return; // the button's own
                        if ([Qt.Key_Left, Qt.Key_Right, Qt.Key_Tab, Qt.Key_Backtab].includes(event.key)) {
                            (cancelButton.activeFocus ? goButton : cancelButton).forceActiveFocus(Qt.TabFocusReason);
                            event.accepted = true;
                            return;
                        }
                    }
                    if (event.key === Qt.Key_Escape) {
                        if (sessionRoot.armed !== "") sessionRoot.disarm();
                        else if (sessionRoot.moreOpen) sessionRoot.moreOpen = false;
                        else sessionRoot.hide();
                    } else if (sessionRoot.moreOpen && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space || event.key === Qt.Key_Down)) {
                        if (event.key === Qt.Key_Down) return;
                        sessionRoot.press("firmware");
                    } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Backtab) {
                        sessionRoot.moreOpen = false; sessionRoot.move(-1);
                    } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Tab) {
                        sessionRoot.moreOpen = false; sessionRoot.move(1);
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                        sessionRoot.press(root.items[sessionRoot.current].id);
                    } else if (event.key === Qt.Key_Home || event.key === Qt.Key_End) {
                        sessionRoot.moreOpen = false;
                        sessionRoot.current = event.key === Qt.Key_Home ? 0 : root.items.length - 1;
                        sessionRoot.disarm();
                    } else if (root.mnemonics[event.key] !== undefined && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                        // wlogout / macOS power dialog letters: L lock, E log out, R restart, S shut down. They
                        // focus + press the button like a click, so the question still comes.
                        const i = root.items.findIndex(x => x.id === root.mnemonics[event.key]);
                        sessionRoot.moreOpen = false;
                        if (sessionRoot.current !== i) { sessionRoot.current = i; sessionRoot.disarm(); }
                        sessionRoot.press(root.items[i].id);
                    } else return;
                    event.accepted = true;
                }
            }

            // ---- content --------------------------------------------------------------------
            ColumnLayout {
                id: content
                anchors.centerIn: parent
                spacing: 28
                opacity: motion.fade
                transform: Translate { y: 16 * motion.shift }

                ColumnLayout { // big numerals, like the clock
                    Layout.alignment: Qt.AlignHCenter
                    spacing: Appearance.spacing.xxs
                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: DateTime.time
                        font.family: Appearance.font.family.numbers
                        font.pixelSize: Appearance.font.pixelSize.gigantic * 2.8 // 64: big numerals, like the clock
                        font.weight: Font.Medium
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: sessionRoot.isPreview ? Translation.tr("Power · preview, nothing will run") : Translation.tr("Power")
                        font.pixelSize: Appearance.font.pixelSize.large
                        color: Appearance.colors.colOnSurfaceVariant
                    }
                }

                RowLayout {
                    id: buttonRow
                    Layout.bottomMargin: moreCard.visible ? -content.spacing * (1 - moreCard.shown) : 0 // the gap to the card grows with it
                    Layout.alignment: Qt.AlignHCenter
                    spacing: Appearance.spacing.xl
                    Repeater {
                        model: root.items
                        delegate: PowerCookie {
                            required property var modelData
                            required property int index
                            Layout.alignment: Qt.AlignTop // a button with a note ("Off while serving") is taller
                            item: modelData
                            focused: sessionRoot.current === index
                            armed: sessionRoot.armed === modelData.id
                            progress: 1
                            onHoveredChanged: if (hovered && !(modelData.disabled ?? false)) { if (sessionRoot.current !== index) { sessionRoot.current = index; sessionRoot.disarm(); } }
                            onClicked: { sessionRoot.current = index; sessionRoot.press(modelData.id); }
                        }
                    }
                }

                // ⋯ overflow card
                Rectangle {
                    id: moreCard
                    property real shown: sessionRoot.moreOpen ? 1 : 0 // makes its room bit by bit: the buttons above glide, not jump
                    Behavior on shown { Anim { type: Anim.Standard } }
                    Layout.alignment: Qt.AlignRight
                    Layout.preferredHeight: Appearance.sizes.headerHeight * shown
                    visible: shown > 0
                    opacity: shown
                    clip: shown < 1
                    implicitWidth: moreRow.implicitWidth + 32
                    Accessible.role: Accessible.Button
                    Accessible.name: Translation.tr("Restart to firmware")
                    Accessible.onPressAction: sessionRoot.press("firmware")
                    radius: Appearance.rounding.card
                    color: Appearance.colors.colCard
                    border.width: 1
                    border.color: Appearance.colors.colCardBorder
                    RowLayout {
                        id: moreRow
                        anchors.centerIn: parent
                        spacing: Appearance.spacing.m
                        MaterialSymbol {
                            text: "memory"
                            iconSize: 22
                            color: sessionRoot.armed === "firmware" ? Appearance.colors.colError : Appearance.colors.colOnSurface
                        }
                        StyledText {
                            text: sessionRoot.armed === "firmware"
                                ? Translation.tr("Restart to firmware?")
                                : Translation.tr("Restart to firmware")
                            font.pixelSize: Appearance.font.pixelSize.normal
                            color: sessionRoot.armed === "firmware" ? Appearance.colors.colError : Appearance.colors.colOnSurface
                        }
                    }
                    HoverLayer { hovered: moreMouse.containsMouse; pressed: moreMouse.pressed }
                    MouseArea {
                        id: moreMouse
                        anchors.fill: parent
                        enabled: sessionRoot.moreOpen
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: sessionRoot.press("firmware")
                    }
                }

                // status line: what is about to happen, or who would be cut off
                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    readonly property var armedItem: root.items.find(x => x.id === sessionRoot.armed) ?? (sessionRoot.armed === "firmware" ? { label: Translation.tr("Restart to firmware") } : undefined)
                    readonly property string remote: {
                        const parts = [];
                        if (cutsAll && RemoteSessions.ssh > 0) parts.push(RemoteSessions.ssh === 1 ? Translation.tr("1 SSH session") : Translation.tr("%1 SSH sessions").arg(RemoteSessions.ssh));
                        if ((cutsAll || at === "logout") && RemoteSessions.rdp > 0) parts.push(Translation.tr("Remote desktop"));
                        return parts.length ? Translation.tr("%1 will be disconnected").arg(parts.join(` ${Translation.tr("and")} `)) : "";
                    }
                    // only for the buttons that cut a session: restart, shut down, firmware and sleep cut all of them, logging
                    // out ends Remote Desktop but not SSH, locking ends nothing. The line keeps its height, so the
                    // buttons never move.
                    readonly property string at: sessionRoot.armed || (root.items[sessionRoot.current]?.id ?? "")
                    readonly property bool cutsAll: ["sleep", "restart", "shutdown", "firmware"].includes(at)
                    Layout.preferredHeight: Math.max(implicitHeight, statusMetrics.height)
                    FontMetrics { id: statusMetrics; font.pixelSize: Appearance.font.pixelSize.normal }
                    text: armedItem ? Translation.tr("%1? Open programs are asked to close first.").arg(armedItem.label) + (remote ? " · " + remote : "") : remote
                    font.pixelSize: Appearance.font.pixelSize.normal
                    color: Appearance.colors.colOnSurface
                }
                RowLayout { // the way back is always in sight; the row keeps its height, so the buttons above never move
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredHeight: Appearance.sizes.controlHeight
                    spacing: Appearance.spacing.s
                    readonly property string what: root.items.find(x => x.id === sessionRoot.armed)?.label ?? Translation.tr("Restart to firmware")
                    SettingsButton {
                        visible: sessionRoot.armed !== ""
                        id: cancelButton
                        question: true
                        label: Translation.tr("Cancel")
                        activeFocusOnTab: false
                        Keys.forwardTo: [keys]
                        onVisibleChanged: sessionRoot.focusRight()
                        onClicked: sessionRoot.hide()
                    }
                    SettingsButton {
                        visible: sessionRoot.armed !== ""
                        label: Translation.tr("%1 now").arg(parent.what)
                        id: goButton
                        question: true
                        destructive: true
                        activeFocusOnTab: false
                        Keys.forwardTo: [keys]
                        onClicked: root.act(sessionRoot.armed)
                    }
                }

                ColumnLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: Appearance.spacing.s
                    Loader {
                        Layout.alignment: Qt.AlignHCenter
                        active: SessionWarnings.downloadRunning
                        visible: active
                        sourceComponent: Rectangle {
                            radius: Appearance.rounding.card
                            color: Appearance.m3colors.m3errorContainer
                            implicitHeight: dlLabel.implicitHeight + 16
                            implicitWidth: dlLabel.implicitWidth + 24
                            StyledText {
                                id: dlLabel
                                anchors.centerIn: parent
                                color: Appearance.m3colors.m3onErrorContainer
                                text: Translation.tr("There might be a download in progress. Check your Downloads folder.")
                            }
                        }
                    }
                    Loader {
                        Layout.alignment: Qt.AlignHCenter
                        active: SessionWarnings.packageManagerRunning
                        visible: active
                        sourceComponent: Rectangle {
                            radius: Appearance.rounding.card
                            color: Appearance.m3colors.m3errorContainer
                            implicitHeight: pmLabel.implicitHeight + 16
                            implicitWidth: pmLabel.implicitWidth + 24
                            StyledText {
                                id: pmLabel
                                anchors.centerIn: parent
                                color: Appearance.m3colors.m3onErrorContainer
                                text: Translation.tr("Your package manager is running")
                            }
                        }
                    }
                }

                Row { // key caps like the Cheatsheet ("← → Enter to choose · Esc to close"), not glyph arrows
                    Layout.alignment: Qt.AlignHCenter
                    spacing: Appearance.spacing.xs
                    KeyCap { key: "←" }
                    KeyCap { key: "→" }
                    KeyCap { key: Translation.tr("Enter") }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colOnSurfaceVariant
                        text: Translation.tr("to choose")
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colOnSurfaceVariant
                        text: "·"; leftPadding: Appearance.spacing.xxs; rightPadding: Appearance.spacing.xxs
                    }
                    KeyCap { key: "L" }
                    KeyCap { key: "E" }
                    KeyCap { key: "R" }
                    KeyCap { key: "S" }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colOnSurfaceVariant
                        text: Translation.tr("lock, log out, restart, shut down")
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colOnSurfaceVariant
                        text: "·"; leftPadding: Appearance.spacing.xxs; rightPadding: Appearance.spacing.xxs
                    }
                    KeyCap { key: Translation.tr("Esc") }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colOnSurfaceVariant
                        text: Translation.tr("to close")
                    }
                }
            }
        }
    }

    LazyLoader { // a program has unsaved work
        active: EndSession.waiting && !GlobalStates.screenLocked
        component: LeavingCard {}
    }

    Timer { // from the lock screen: nobody can answer the program there, so nothing is lost and it is said
        interval: 4000
        running: EndSession.waiting && GlobalStates.screenLocked
        onTriggered: {
            const names = EndSession.blockers.map(b => b.name).join(", ").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); // markup
            EndSession.cancel();
            Quickshell.execDetached(["notify-send", "-a", "NexusOS", "-u", "critical", "-i", "dialog-warning", Translation.tr("The computer stays on"),
                names ? Translation.tr("Not saved yet: %1. Unlock, save your work and try again.").arg(names) : EndSession.unknown ? Translation.tr("The desktop does not say which programs are open. Unlock and try again.") : Translation.tr("Programs are being installed. Try again in a few minutes.")]);
        }
    }

    IpcHandler {
        target: "session"
        function toggle(): void { root.preview = false; GlobalStates.sessionOpen = !GlobalStates.sessionOpen; }
        function close(): void { GlobalStates.sessionOpen = false; }
        // log out / restart / shut down at once, but never over unsaved work (the shortcut with five keys)
        function leave(id: string): void { if (["logout", "restart", "shutdown"].includes(id)) Session.powerAction(id); }
        // from a key (scripts/session/leave-key.sh), with the second it was pressed: a shell that was frozen must not start leaving later
        function leaveAt(id: string, at: string): void { if (Math.abs(Date.now() / 1000 - Number(at)) < 5) leave(id); }
        function open(): void { root.preview = false; GlobalStates.sessionOpen = true; }
        // dry run: opens the menu but never runs anything (screenshots)
        function preview(): void { root.preview = true; root.lastPreviewAction = ""; GlobalStates.sessionOpen = true; }
        function state(): string {
            return JSON.stringify({ open: GlobalStates.sessionOpen, preview: root.preview, lastPreviewAction: root.lastPreviewAction,
                ssh: RemoteSessions.ssh, rdp: RemoteSessions.rdp });
        }
    }

    GlobalShortcut {
        name: "sessionToggle"
        description: "Toggles session screen on press"
        onPressed: { root.preview = false; GlobalStates.sessionOpen = !GlobalStates.sessionOpen; }
    }
    GlobalShortcut {
        name: "sessionOpen"
        description: "Opens session screen on press"
        onPressed: { root.preview = false; GlobalStates.sessionOpen = true; }
    }
    GlobalShortcut {
        name: "sessionClose"
        description: "Closes session screen on press"
        onPressed: GlobalStates.sessionOpen = false
    }
}
