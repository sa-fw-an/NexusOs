import qs.modules.common.motion
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components

// Settings › Privacy & Security › Fingerprint: enrolled fingers (max 3), add/remove,
// lock screen toggle and a test. Talks to fprintd through scripts/fingerprint/fp.sh.
SettingsPage {
    id: page
    title: Translation.tr("Fingerprint")
    backTo: "Screen lock & privacy" // the page name in the nav

    readonly property string helper: Quickshell.shellPath("scripts/fingerprint/fp.sh")
    readonly property int maxFingers: 3

    property bool loaded: false
    property bool hasDevice: true
    property bool installed: true // fprintd
    property bool refused: false  // the list may not be read
    property int stages: 15
    property var fingers: []          // fprintd finger ids, e.g. "right-index-finger"
    property string message: ""

    readonly property var fingerParts: ["thumb", "index-finger", "middle-finger", "ring-finger", "little-finger"]
    function fingerLabel(id) {
        const side = id.startsWith("left") ? "Left" : "Right";
        const part = id.replace(/^(left|right)-/, "").replace(/-finger$/, "");
        return Translation.tr(part === "thumb" ? `${side} thumb` : `${side} ${part} finger`);
    }
    function partLabel(part) {
        const p = part.replace(/-finger$/, "");
        return Translation.tr(p.charAt(0).toUpperCase() + p.slice(1));
    }

    Runner { id: runner }
    function refresh() {
        runner.run(["bash", page.helper, "list"], (code, out) => {
            const lines = out.split("\n");
            page.hasDevice = lines.includes("device: yes");
            page.installed = !lines.includes("device: missing");
            page.refused = lines.includes("error: permission");
            const st = lines.find(l => l.startsWith("stages: "));
            if (st) page.stages = Number(st.slice(8)) || 15;
            page.fingers = lines.filter(l => l.startsWith("finger: ")).map(l => l.slice(8));
            page.loaded = true;
        });
    }
    Component.onCompleted: refresh()
    Component.onDestruction: {   // never leave the sensor claimed
        if (enrollProc.running) enrollProc.signal(15);
        if (verifyProc.running) verifyProc.signal(15);
    }

    // ------------------------------------------------------------------ page
    SettingsGroup {
        title: Translation.tr("Fingerprints")
        description: Translation.tr("Unlock the screen with a touch on the fingerprint sensor.")
            + (page.hasDevice ? " " + Translation.tr("Add up to %1 fingers you might use to unlock.").arg(page.maxFingers) : "")
        headerSuffix: StyledText {
            visible: page.loaded && page.hasDevice
            text: Translation.tr("%1 of %2").arg(page.fingers.length).arg(page.maxFingers)
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colSubtext
        }

        SettingsRow {
            visible: !page.loaded
            title: Translation.tr("Checking the sensor…")
            minHeight: 48
        }
        SettingsRow {
            visible: page.loaded && !page.hasDevice
            title: page.installed ? Translation.tr("No fingerprint sensor found") : Translation.tr("fprintd isn't installed")
            subtitle: page.installed ? Translation.tr("fprintd can't see a supported sensor.") : Translation.tr("Fingerprints need the package fprintd.")
        }
        SettingsRow {
            visible: page.loaded && page.hasDevice && page.fingers.length === 0
            title: page.refused ? Translation.tr("The saved fingerprints could not be read") : Translation.tr("No fingerprints yet")
            subtitle: page.refused ? Translation.tr("The system refused it.") : Translation.tr("Add one to unlock the screen with a touch.")
        }

        Repeater {
            model: page.fingers
            delegate: SettingsRow {
                id: fingerRow
                required property string modelData
                FingerRowContent {
                    icon: "fingerprint"
                    label: page.fingerLabel(fingerRow.modelData)
                    SettingsButton {
                        label: Translation.tr("Remove")
                        destructive: true
                        onClicked: {
                            confirmRemove.finger = fingerRow.modelData;
                            confirmRemove.open();
                        }
                    }
                }
            }
        }

        SettingsRow {
            id: addRow
            visible: page.loaded && page.hasDevice && page.fingers.length < page.maxFingers
            clickable: true
            onClicked: addDialog.begin()
            FingerRowContent {
                icon: "add"
                label: Translation.tr("Add a fingerprint")
                accent: true
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Use")
        visible: page.hasDevice
        CfgSwitch {
            title: Translation.tr("Use fingerprint to unlock the screen")
            subtitle: Translation.tr("After 5 tries that don't match, the lock screen asks for your password.")
            path: "lock.fingerprint.unlock"
        }
        SettingsRow {
            title: Translation.tr("Test your fingerprint")
            subtitle: Translation.tr("Check that the sensor recognises you.")
            enabled: page.fingers.length > 0
            SettingsButton {
                label: Translation.tr("Test…")
                enabled: page.fingers.length > 0
                onClicked: testDialog.open()
            }
        }
        SettingsRow {
            visible: page.message.length > 0
            title: page.message
            minHeight: 44
        }
    }

    // Icon disc + label (+ trailing controls) inside a SettingsRow
    component FingerRowContent: RowLayout {
        id: frc
        property string icon
        property string label
        property bool accent: false
        default property alias trailing: trailingSlot.data
        Layout.fillWidth: true
        spacing: Appearance.spacing.l
        Rectangle {
            implicitWidth: 32
            implicitHeight: 32
            radius: 16
            color: frc.accent ? "transparent" : Appearance.colors.colSecondaryContainer
            MaterialSymbol {
                anchors.centerIn: parent
                text: frc.icon
                iconSize: 20
                color: frc.accent ? Appearance.colors.colPrimary : Appearance.colors.colOnSecondaryContainer
            }
        }
        StyledText {
            Layout.fillWidth: true
            text: frc.label
            elide: Text.ElideRight
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: frc.accent ? Font.Medium : Font.Normal
            color: frc.accent ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
        }
        RowLayout {
            id: trailingSlot
            spacing: Appearance.spacing.s
        }
    }

    // ------------------------------------------------------------------ remove
    SettingsDialog {
        id: confirmRemove
        property string finger: ""
        title: Translation.tr("Remove %1?").arg(page.fingerLabel(confirmRemove.finger || "right-thumb").toLowerCase())
        description: Translation.tr("You won't be able to unlock with this finger until you add it again.")
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: confirmRemove.close() },
            SettingsButton {
                label: Translation.tr("Remove")
                destructive: true
                onClicked: {
                    const f = confirmRemove.finger;
                    confirmRemove.close();
                    page.message = "";
                    runner.act(["bash", page.helper, "delete", f], (code, out) => {
                        if (code !== 0)
                            page.message = /PermissionDenied|Not Authorized/.test(out)
                                ? Translation.tr("Not removed: permission was not given.") : Translation.tr("The fingerprint couldn't be removed.");
                        page.refresh();
                    });
                }
            }
        ]
    }

    // ------------------------------------------------------------------ add
    Process {
        id: enrollProc
        property bool cancelled: false
        stdout: SplitParser {
            onRead: line => addDialog.handleLine(line)
        }
        onExited: (code, status) => addDialog.handleExit(code)
    }
    Timer { // SIGINT didn't end it: terminate (fprintd releases the sensor when the client goes away)
        id: enrollKill
        interval: 1500
        onTriggered: if (enrollProc.running) enrollProc.signal(15)
    }

    SettingsDialog {
        id: addDialog
        // choose | starting | enrolling | success | error
        property string step: "choose"
        property string picked: ""
        property int done: 0
        property string instruction: ""
        property string hint: ""
        property string lastLine: ""
        readonly property bool busy: step === "starting" || step === "enrolling"

        width: 500
        closePolicy: busy ? Popup.CloseOnEscape : Popup.CloseOnEscape | Popup.CloseOnPressOutside
        title: step === "choose" ? Translation.tr("Add a fingerprint") : page.fingerLabel(picked)
        description: step === "choose" ? Translation.tr("Choose the finger you want to add.") : ""

        function begin() {
            page.message = "";
            addDialog.step = "choose";
            addDialog.picked = "";
            addDialog.open();
        }
        property bool restartPending: false
        function startEnroll() {
            if (verifyProc.running) verifyProc.signal(15);
            if (enrollProc.running) {   // previous attempt still shutting down: start once it has exited
                addDialog.step = "starting";
                addDialog.restartPending = true;
                addDialog.cancelEnroll();
                return;
            }
            addDialog.done = 0;
            addDialog.lastLine = "";
            addDialog.instruction = Translation.tr("Getting the sensor ready…");
            addDialog.hint = Translation.tr("If a permission prompt appears, confirm it first.");
            addDialog.step = "starting";
            enrollProc.cancelled = false;
            enrollProc.command = ["bash", page.helper, "enroll", addDialog.picked];
            enrollProc.running = true;
        }
        function cancelEnroll() {
            if (!enrollProc.running) return;
            enrollProc.cancelled = true;
            enrollProc.signal(2);
            enrollKill.restart();
        }
        function fail(text, hintText) {
            addDialog.step = "error";
            addDialog.instruction = text;
            addDialog.hint = hintText ?? "";
            if (enrollProc.running) addDialog.cancelEnroll();
        }
        function stageText() {
            const d = addDialog.done, n = page.stages;
            if (d < Math.ceil(n / 3)) return [Translation.tr("Lift and touch again"), Translation.tr("Hold your finger flat for a second each time.")];
            if (d < Math.ceil(n * 2 / 3)) return [Translation.tr("Move your finger slightly"), Translation.tr("Touch with a slightly different part each time.")];
            if (d < n) return [Translation.tr("Now the edges of your finger"), Translation.tr("Tilt it a little left and right between touches.")];
            return [Translation.tr("Almost done"), ""];
        }
        function handleLine(line) {
            const l = line.trim();
            if (!l.length || addDialog.step === "error" || addDialog.step === "success") return;
            addDialog.lastLine = l;
            const r = s => l.includes(s);
            if (r("Enrolling") && addDialog.step === "starting") {
                addDialog.step = "enrolling";
                addDialog.instruction = Translation.tr("Touch the sensor");
                addDialog.hint = Translation.tr("Place your finger flat on the fingerprint sensor, then lift.");
            } else if (r("enroll-stage-passed")) {
                addDialog.step = "enrolling";
                addDialog.done = Math.min(page.stages, addDialog.done + 1);
                const t = addDialog.stageText();
                addDialog.instruction = t[0];
                addDialog.hint = t[1];
            } else if (r("enroll-completed")) {
                addDialog.done = page.stages;
                addDialog.step = "success";
                addDialog.instruction = Translation.tr("Fingerprint added");
                addDialog.hint = Translation.tr("You can now unlock with your %1.").arg(page.fingerLabel(addDialog.picked).toLowerCase());
                page.refresh();
            } else if (r("enroll-swipe-too-short")) {
                addDialog.instruction = Translation.tr("Too short, hold a bit longer");
                addDialog.hint = Translation.tr("Keep your finger on the sensor for about a second.");
                progress.nudge();
            } else if (r("enroll-finger-not-centered")) {
                addDialog.instruction = Translation.tr("Centre your finger");
                addDialog.hint = Translation.tr("Cover the middle of the sensor.");
                progress.nudge();
            } else if (r("enroll-retry-scan")) {
                addDialog.instruction = Translation.tr("Try a different part of your finger");
                addDialog.hint = Translation.tr("That touch was too similar or unclear.");
                progress.nudge();
            } else if (r("enroll-remove-and-retry")) {
                addDialog.instruction = Translation.tr("Lift your finger and try again");
                addDialog.hint = "";
                progress.nudge();
            } else if (r("enroll-duplicate")) {
                addDialog.fail(Translation.tr("Already added"), Translation.tr("This fingerprint is already saved for another finger."));
            } else if (r("enroll-data-full")) {
                addDialog.fail(Translation.tr("The sensor is full"), Translation.tr("Remove a fingerprint, then try again."));
            } else if (r("enroll-disconnected")) {
                addDialog.fail(Translation.tr("The sensor was disconnected"), "");
            } else if (r("enroll-failed") || r("enroll-unknown-error")) {
                addDialog.fail(Translation.tr("The fingerprint couldn't be added"), Translation.tr("Try again, and lift your finger completely between touches."));
            } else if (r("PermissionDenied") || r("Not Authorized")) {
                addDialog.fail(Translation.tr("Permission was not given"), Translation.tr("Adding a fingerprint needs your password."));
            } else if (r("AlreadyInUse") || r("already claimed") || r("Device was already claimed") || r("busy")) {
                addDialog.fail(Translation.tr("The sensor is busy"), Translation.tr("Another app is using it. Close it and try again."));
            } else if (r("No devices available")) {
                addDialog.fail(Translation.tr("No fingerprint sensor found"), "");
            }
        }
        function handleExit(code) {
            enrollKill.stop();
            if (addDialog.restartPending) {
                addDialog.restartPending = false;
                if (addDialog.visible) addDialog.startEnroll();
                return;
            }
            if (enrollProc.cancelled || addDialog.step === "success" || addDialog.step === "error") return;
            if (addDialog.step === "starting" || addDialog.step === "enrolling")
                addDialog.fail(Translation.tr("The fingerprint couldn't be added"), addDialog.lastLine);
        }

        onClosed: {
            addDialog.restartPending = false;
            addDialog.cancelEnroll();
        }

        // Step 1: pick a finger
        RowLayout {
            visible: addDialog.step === "choose"
            Layout.fillWidth: true
            spacing: Appearance.spacing.m
            Repeater {
                model: ["left", "right"]
                delegate: ColumnLayout {
                    id: handCol
                    required property string modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    spacing: Appearance.spacing.xs
                    StyledText {
                        Layout.leftMargin: Appearance.spacing.xs
                        Layout.bottomMargin: Appearance.spacing.xxs
                        text: handCol.modelData === "left" ? Translation.tr("Left hand") : Translation.tr("Right hand")
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colSubtext
                    }
                    Repeater {
                        model: page.fingerParts
                        delegate: Rectangle {
                            id: opt
                            required property string modelData
                            readonly property string fid: `${handCol.modelData}-${opt.modelData}`
                            readonly property bool taken: page.fingers.includes(opt.fid)
                            readonly property bool selected: addDialog.picked === opt.fid
                            Layout.fillWidth: true
                            implicitHeight: 40
                            radius: Appearance.rounding.verysmall
                            color: opt.selected ? Appearance.colors.colSelected
                                : optMouse.containsMouse && !opt.taken ? Appearance.colors.colLayer2Hover : "transparent"
                            border.width: opt.activeFocus ? 2 : opt.selected ? 0 : 1
                            border.color: opt.activeFocus ? (opt.selected ? Appearance.colors.colOnSelected : Appearance.colors.colFocus) : Qt.alpha(Appearance.colors.colOutlineVariant, 0.6)
                            // Tab to a finger, Space picks it, Enter picks it and goes on
                            activeFocusOnTab: !opt.taken
                            function pick() { if (!opt.taken) addDialog.picked = opt.fid; }
                            Keys.onSpacePressed: opt.pick()
                            Keys.onReturnPressed: { opt.pick(); addDialog.startEnroll(); }
                            Keys.onEnterPressed: { opt.pick(); addDialog.startEnroll(); }
                            Accessible.role: Accessible.RadioButton
                            Accessible.name: page.fingerLabel(opt.fid) + (opt.taken ? ", " + Translation.tr("Added") : "")
                            Accessible.checkable: true
                            Accessible.checked: opt.selected
                            Accessible.onPressAction: opt.pick()
                            Behavior on color { CAnim { baseDuration: Appearance.animation.motion.fastEffects } }
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: Appearance.spacing.m
                                anchors.rightMargin: Appearance.spacing.s
                                spacing: Appearance.spacing.s
                                StyledText {
                                    Layout.fillWidth: true
                                    text: page.partLabel(opt.modelData)
                                    opacity: opt.taken ? 0.38 : 1
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    color: opt.selected ? Appearance.colors.colOnSelected : Appearance.colors.colOnLayer1
                                }
                                StyledText {
                                    visible: opt.taken
                                    text: Translation.tr("Added")
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                    color: Appearance.colors.colSubtext
                                }
                                MaterialSymbol {
                                    visible: opt.selected
                                    text: "check"
                                    iconSize: 18
                                    color: Appearance.colors.colOnSelected
                                }
                            }
                            MouseArea {
                                id: optMouse
                                anchors.fill: parent
                                enabled: !opt.taken
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: opt.pick()
                                onDoubleClicked: { opt.pick(); addDialog.startEnroll(); }
                            }
                        }
                    }
                }
            }
        }

        // Steps 2-4: progress, result
        ColumnLayout {
            visible: addDialog.step !== "choose"
            Layout.fillWidth: true
            Layout.topMargin: Appearance.spacing.xs
            spacing: Appearance.spacing.s
            FingerprintProgress {
                id: progress
                Layout.alignment: Qt.AlignHCenter
                Layout.bottomMargin: Appearance.spacing.s
                stages: page.stages
                done: addDialog.done
                mode: addDialog.step === "success" ? "success" : addDialog.step === "error" ? "error"
                    : addDialog.step === "enrolling" ? "waiting" : "idle"
            }
            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: addDialog.step === "success" ? Translation.tr("Done") : Translation.tr("%1 of %2").arg(addDialog.done).arg(page.stages)
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
            }
            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: addDialog.instruction
                font.pixelSize: Appearance.font.pixelSize.large
                font.weight: Font.Medium
                color: addDialog.step === "error" ? Appearance.colors.colError : Appearance.colors.colOnLayer0
                animateChange: true
            }
            StyledText {
                Layout.fillWidth: true
                Layout.preferredHeight: 38   // two lines reserved: no jumps between messages
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignTop
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                text: addDialog.hint
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
            }
        }

        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton {
                visible: addDialog.step !== "success"
                label: addDialog.step === "error" ? Translation.tr("Close") : Translation.tr("Cancel")
                onClicked: addDialog.close()
            },
            SettingsButton {
                visible: addDialog.step === "choose"
                label: Translation.tr("Continue")
                suggested: true
                enabled: addDialog.picked.length > 0
                onClicked: addDialog.startEnroll()
            },
            SettingsButton {
                visible: addDialog.step === "error"
                label: Translation.tr("Try again")
                suggested: true
                onClicked: addDialog.startEnroll()
            },
            SettingsButton {
                visible: addDialog.step === "success"
                label: Translation.tr("Done")
                suggested: true
                onClicked: addDialog.close()
            }
        ]
    }

    // ------------------------------------------------------------------ test
    Process {
        id: verifyProc
        property bool cancelled: false
        stdout: SplitParser {
            onRead: line => testDialog.handleLine(line)
        }
        onExited: (code, status) => testDialog.handleExit(code)
    }
    Timer {
        id: verifyRestart
        interval: 1100
        onTriggered: testDialog.start()
    }

    SettingsDialog {
        id: testDialog
        // scanning | match | nomatch | error | idle
        property string result: "idle"
        property string msg: ""
        property string note: ""
        width: 420
        title: Translation.tr("Test your fingerprint")

        function start() {
            if (verifyProc.running) { verifyRestart.restart(); return; }
            testDialog.result = "scanning";
            testDialog.msg = Translation.tr("Touch the sensor");
            testDialog.note = Translation.tr("Use one of your added fingers.");
            verifyProc.cancelled = false;
            verifyProc.command = ["bash", page.helper, "verify"];
            verifyProc.running = true;
        }
        function stop() {
            verifyRestart.stop();
            if (!verifyProc.running) return;
            verifyProc.cancelled = true;
            verifyProc.signal(2);
            verifyKill.restart();
        }
        function handleLine(line) {
            const l = line.trim();
            const r = s => l.includes(s);
            if (r("verify-match")) {
                testDialog.result = "match";
                testDialog.msg = Translation.tr("Recognised");
                testDialog.note = Translation.tr("This finger unlocks the screen.");
            } else if (r("verify-no-match")) {
                testDialog.result = "nomatch";
                testDialog.msg = Translation.tr("Not recognised");
                testDialog.note = Translation.tr("Try again, or add this finger.");
                indicator.fail();
                verifyRestart.restart();
            } else if (r("verify-retry-scan") || r("verify-swipe-too-short") || r("verify-finger-not-centered") || r("verify-remove-and-retry")) {
                testDialog.msg = Translation.tr("Try again");
                testDialog.note = Translation.tr("Hold your finger flat on the sensor for a second.");
                indicator.fail();
            } else if (r("PermissionDenied") || r("Not Authorized")) {
                testDialog.result = "error"; testDialog.msg = Translation.tr("Permission was not given"); testDialog.note = "";
            } else if (r("AlreadyInUse") || r("already claimed") || r("busy")) {
                testDialog.result = "error"; testDialog.msg = Translation.tr("The sensor is busy"); testDialog.note = Translation.tr("Another app is using it.");
            } else if (r("NoEnrolledPrints") || r("No fingerprints")) {
                testDialog.result = "error"; testDialog.msg = Translation.tr("No fingerprints added"); testDialog.note = "";
            }
        }
        function handleExit(code) {
            verifyKill.stop();
            if (verifyProc.cancelled) return;
            if (testDialog.result === "scanning") {
                testDialog.result = "error";
                testDialog.msg = Translation.tr("The sensor didn't respond");
                testDialog.note = Translation.tr("Try again in a moment.");
            }
        }
        onOpened: start()
        onClosed: stop()

        Timer {
            id: verifyKill
            interval: 1500
            onTriggered: if (verifyProc.running) verifyProc.signal(15)
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: Appearance.spacing.s
            spacing: Appearance.spacing.s
            FingerprintIndicator {
                id: indicator
                Layout.alignment: Qt.AlignHCenter
                Layout.bottomMargin: Appearance.spacing.m
                size: 96
                fpState: testDialog.result === "match" ? "success" : testDialog.result === "scanning" || testDialog.result === "nomatch" ? "scanning" : "idle"
                failHoldMs: 1100
            }
            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: testDialog.msg
                font.pixelSize: Appearance.font.pixelSize.large
                font.weight: Font.Medium
                color: testDialog.result === "nomatch" || testDialog.result === "error" ? Appearance.colors.colError : Appearance.colors.colOnLayer0
                animateChange: true
            }
            StyledText {
                Layout.fillWidth: true
                Layout.preferredHeight: 20
                horizontalAlignment: Text.AlignHCenter
                text: testDialog.note
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
            }
        }

        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton {
                visible: testDialog.result === "match" || testDialog.result === "error"
                label: Translation.tr("Test again")
                onClicked: testDialog.start()
            },
            SettingsButton {
                label: Translation.tr("Close")
                suggested: testDialog.result === "match"
                onClicked: testDialog.close()
            }
        ]
    }
}
