pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.common
import Quickshell
import Quickshell.Io
import Quickshell.Services.Polkit

Singleton {
    id: root
    property alias agent: polkitAgent
    // Several programs may ask at the same time. Quickshell (agentimpl.cpp) shows a new request at once and
    // forgets the one that was there: its program waited for ever. The forgotten request still works, so they are kept here, newest last.
    // The newest is shown first: while the agent has one, an answer to an older one would throw the newer one away.
    property var asked: []
    property bool active: false
    property var flow: null
    signal nextRequest() // another question than the one before is on the screen
    property bool interactionAvailable: false
    // the last answer was refused ("Sorry, that didn't work", GNOME Shell polkitAgent); cleared on the next try
    property bool failed: false
    // polkit-1's PAM stack asks for a fingerprint first (pam_fprintd): it needs no typed answer and says so only
    // in the supplementary message ("Place your finger on the fingerprint reader"), which the dialog never showed
    // the state below is a snapshot written only from signal handlers, never a binding on the flow.
    // After a hot reload takes over the polkit listener, the OLD PolkitAgent keeps its flow binding to the shared
    // listener (quickshell services/polkit/qml.cpp:23-25, agentimpl.cpp:66-77), and the old singleton outlives its
    // engine being interrupted (core/generation.cpp:88-114). A dialog in flight during a reload re-ran the old
    // bindings there: undefined, "Unable to assign [undefined]". Handlers do not run in an interrupted engine.
    property bool responseRequired: false
    property string supplementary: ""
    property bool supplementaryIsError: false
    property string cleanMessage: ""
    property string promptText: ""
    property bool responseVisible: false
    property string actionId: "" // what is asked for, as polkit names it
    property string account: ""  // whose password is wanted
    // a plain title from the action's owner; polkit does not say which program asks, so neither do we (the message
    // under it is polkit's own, and pkexec puts the command there)
    readonly property string title: {
        const t = [["org.freedesktop.policykit.exec", Translation.tr("Run a command as administrator")],
            ["org.freedesktop.systemd1.", Translation.tr("Change a system service")],
            ["org.freedesktop.login1.", Translation.tr("Power and sessions")],
            ["org.freedesktop.NetworkManager.", Translation.tr("Change network settings")],
            ["org.freedesktop.ModemManager1.", Translation.tr("Change network settings")],
            ["org.freedesktop.network1.", Translation.tr("Change network settings")],
            ["org.freedesktop.resolve1.", Translation.tr("Change network settings")],
            ["org.freedesktop.udisks2.", Translation.tr("Disks and drives")],
            ["org.freedesktop.timedate1.", Translation.tr("Change the date and time")],
            ["org.freedesktop.locale1.", Translation.tr("Change the system language")],
            ["org.freedesktop.hostname1.", Translation.tr("Change the computer's name")],
            ["org.freedesktop.accounts.", Translation.tr("Change user accounts")],
            ["net.reactivated.fprint.", Translation.tr("Fingerprints")]].find(e => root.actionId.startsWith(e[0]));
        return t ? t[1] : Translation.tr("Authentication needed");
    }
    readonly property string cleanPrompt: {
        const cleanedInputPrompt = root.promptText.endsWith(":") ? root.promptText.slice(0, -1) : root.promptText;
        return cleanedInputPrompt || (root.responseVisible ? Translation.tr("Input") : Translation.tr("Password"));
    }
    function sync() {
        const f = root.flow;
        // the request is over: keep its texts while the dialog fades out
        if (!f) { root.responseRequired = false; return; }
        root.responseRequired = f?.isResponseRequired ?? false;
        root.supplementary = (f?.supplementaryMessage ?? "").trim();
        root.supplementaryIsError = f?.supplementaryIsError ?? false;
        const m = f?.message ?? "";
        root.cleanMessage = m.endsWith(".") ? m.slice(0, -1) : m;
        root.promptText = (f?.inputPrompt ?? "").trim();
        root.responseVisible = f?.responseVisible ?? false;
        root.actionId = f?.actionId ?? "";
        root.account = f?.selectedIdentity?.displayName ?? "";
    }
    Component.onCompleted: root.follow()
    // called by shell.qml: the service must be there when the shell starts. Loaded only with the window, it comes after the old shell of a reload is
    // gone, and the agent then ends every open question itself.
    function load() {}

    // A reload of the shell hands the new one only the newest question; the older ones go along here and are asked as before. Refusing them would be
    // simpler, but PAM counts each question that ends without an answer as a wrong password, and the third locks the account for ten minutes.
    PersistentProperties { // a list does not survive the change of engine, single objects do
        id: kept
        reloadableId: "polkitOlder"
        property QtObject a: null
        property QtObject b: null
        property QtObject c: null
        property QtObject d: null
        onReloaded: {
            const l = [kept.a, kept.b, kept.c, kept.d].filter(f => f && !f.isCompleted && !root.asked.includes(f));
            if (!l.length) return;
            root.asked = l.concat(root.asked);
            root.follow();
        }
    }

    function follow() {
        const now = polkitAgent.flow;
        const before = root.asked[root.asked.length - 1];
        let l = root.asked.filter(f => f && !f.isCompleted);
        // taken away by the agent without an answer (an older request was finished meanwhile, by a finger): say no, else its program waits for ever
        if (!now && before && before === root.agentFlow && l.includes(before)) {
            l = l.filter(f => f !== before);
            before.cancelAuthenticationRequest();
        }
        root.agentFlow = now;
        if (now && !now.isCompleted && !l.includes(now)) l.push(now);
        root.asked = l;
        const older = l.filter(f => f !== now).slice(-4);
        ["a", "b", "c", "d"].forEach((k, i) => kept[k] = older[i] ?? null);
        root.show();
    }
    property var agentFlow: null
    function show() {
        const f = root.asked[root.asked.length - 1] ?? null;
        const other = f !== root.flow;
        flowConn.target = f;
        root.flow = f;
        if (f && other) {
            root.failed = false;
            root.interactionAvailable = true;
        }
        root.sync();
        root.active = f !== null;
        if (f && other) root.nextRequest();
    }

    // The agent does not say when the program of a forgotten request has ended. pkexec is most of them: it becomes the program it starts, so
    // one that is still called pkexec is still waiting. Fewer of them than questions: the question without a program goes. Runs only then.
    // Not while the agent has a question of its own: ending an older one would throw that away.
    Timer {
        running: root.asked.length > 0 && !root.asked.includes(root.agentFlow)
        triggeredOnStart: true
        interval: 1500
        repeat: true
        onTriggered: if (!waiting.running) waiting.running = true
    }
    Process {
        id: waiting
        command: ["sh", "-c", "for p in $(pgrep -x pkexec); do tr '\\0\\n' '  ' < /proc/$p/cmdline; echo; done"]
        stdout: StdioCollector { onStreamFinished: root.drop(text.split("\n").filter(l => l.length > 0)) }
    }
    function drop(waits) {
        const asks = root.asked.filter(f => f && !f.isCompleted && f.actionId === "org.freedesktop.policykit.exec");
        if (waits.length >= asks.length || root.asked.includes(root.agentFlow)) return;
        const names = waits.map(l => l.split(" ").slice(1).filter(w => !w.startsWith("-"))[0]?.split("/").pop() ?? "");
        const gone = asks.length === 1 ? asks : asks.filter(f => !names.some(n => n && f.message.includes(n)));
        for (const f of gone.slice(0, asks.length - waits.length)) f.cancelAuthenticationRequest();
        if (gone.length) root.follow();
    }

    // ---- pam_faillock: after `deny` wrong passwords the right one is refused too, and nobody said so before or after
    property int triesLeft: -1        // -1: not known (no pam_faillock, or another account's password is asked for: that count is not ours to read)
    property real lockedUntil: 0      // ms, 0 = not locked, Infinity = until an administrator unlocks it
    property int lockMinutes: 10
    readonly property string lockNote: root.lockedUntil === Infinity ? Translation.tr("Too many wrong tries. The account is locked.")
        : root.lockedUntil > 0 ? Translation.tr("Too many wrong tries. The right password works again at %1.").arg(Qt.locale().toString(new Date(root.lockedUntil), Config.options?.time.format ?? "hh:mm"))
        : root.triesLeft === 1 ? Translation.tr("One more wrong try locks the account for %1 minutes.").arg(root.lockMinutes) : ""
    onNextRequest: tallyLater.restart()
    onFailedChanged: if (root.failed) tallyLater.restart()
    Timer { id: tallyLater; interval: 60; onTriggered: if (!tally.running) tally.running = true }
    Timer { // open again by itself
        running: root.active && root.lockedUntil > 0 && root.lockedUntil !== Infinity
        interval: 5000
        repeat: true
        onTriggered: if (Date.now() > root.lockedUntil) tallyLater.restart()
    }
    Process {
        id: tally
        command: ["sh", "-c", "grep -qs '^[^#]*pam_faillock' /etc/pam.d/polkit-1 /etc/pam.d/system-auth /etc/pam.d/common-auth || exit 0; id -un; grep -sE '^[[:space:]]*(deny|fail_interval|unlock_time)[[:space:]]*=' /etc/security/faillock.conf; echo --; faillock --user \"$(id -un)\""]
        stdout: StdioCollector { onStreamFinished: root.readTally(text) }
    }
    function readTally(text) {
        root.triesLeft = -1;
        root.lockedUntil = 0;
        const [conf, list] = text.split("--\n");
        if (list === undefined || (root.flow?.selectedIdentity?.string ?? "") !== conf.split("\n")[0]) return;
        const num = (k, d) => { const m = conf.match(new RegExp(`^\\s*${k}\\s*=\\s*(\\w+)`, "m")); return !m ? d : m[1] === "never" ? 0 : Number(m[1]); };
        const deny = num("deny", 3), unlock = num("unlock_time", 600);
        const at = list.split("\n").map(l => l.match(/^(\d+)-(\d+)-(\d+) (\d+):(\d+):(\d+)\s.*\sV\s*$/)).filter(m => m)
            .map(m => new Date(+m[1], m[2] - 1, +m[3], +m[4], +m[5], +m[6]).getTime());
        if (!deny) return;
        const last = Math.max(0, ...at); // counted as pam_faillock.c does: from the last one back
        const span = num("fail_interval", 900) * 1000;
        const n = at.filter(t => last - t < span).length;
        const until = unlock ? last + unlock * 1000 : Infinity;
        root.lockMinutes = Math.ceil(unlock / 60);
        if (n >= deny && until > Date.now()) root.lockedUntil = until;
        else if (unlock) root.triesLeft = n >= deny ? deny : deny - at.filter(t => Date.now() - t < span).length; // the next failure drops older ones
    }

    function cancel() {
        root.flow?.cancelAuthenticationRequest()
    }

    function submit(string) {
        if (string.length === 0 && !root.responseVisible) return; // PAM would count an empty Enter as a wrong password (the lock screen does the same)
        root.interactionAvailable = false
        root.failed = false
        root.flow?.submit(string)
    }

    Connections {
        target: polkitAgent
        function onFlowChanged() { root.follow(); }
    }
    Connections {
        id: flowConn
        target: null // set from the handlers above, not bound (see the note at the top)
        ignoreUnknownSignals: true
        function onAuthenticationFailed() {
            root.interactionAvailable = true;
            root.failed = true;
        }
        function onIsCompletedChanged() { root.follow(); }
        function onIsResponseRequiredChanged() { root.sync(); }
        function onSupplementaryMessageChanged() { root.sync(); }
        function onSupplementaryIsErrorChanged() { root.sync(); }
        function onInputPromptChanged() { root.sync(); }
        function onResponseVisibleChanged() { root.sync(); }
        function onSelectedIdentityChanged() { root.sync(); }
    }

    PolkitAgent {
        id: polkitAgent
        onAuthenticationRequestStarted: root.follow()
    }
}
