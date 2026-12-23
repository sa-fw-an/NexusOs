pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Polkit

Singleton {
    id: root
    property alias agent: polkitAgent
    property alias active: polkitAgent.isActive
    property alias flow: polkitAgent.flow
    property bool interactionAvailable: false
    // lock2: the last answer was refused ("Sorry, that didn't work", GNOME Shell polkitAgent); cleared on the next try
    property bool failed: false
    // lock2: polkit-1's PAM stack asks for a fingerprint first (pam_fprintd): it needs no typed answer and says so only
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
        const f = polkitAgent.flow;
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
    Component.onCompleted: { flowConn.target = polkitAgent.flow; root.sync(); }

    function cancel() {
        root.flow?.cancelAuthenticationRequest()
    }

    function submit(string) {
        root.flow.submit(string)
        root.interactionAvailable = false
        root.failed = false
    }

    Connections {
        target: polkitAgent
        function onFlowChanged() { flowConn.target = polkitAgent.flow; root.sync(); }
    }
    Connections {
        id: flowConn
        target: null // set from the handlers above, not bound (see the note at the top)
        ignoreUnknownSignals: true
        function onAuthenticationFailed() {
            root.interactionAvailable = true;
            root.failed = true;
        }
        function onIsResponseRequiredChanged() { root.sync(); }
        function onSupplementaryMessageChanged() { root.sync(); }
        function onSupplementaryIsErrorChanged() { root.sync(); }
        function onInputPromptChanged() { root.sync(); }
        function onResponseVisibleChanged() { root.sync(); }
        function onSelectedIdentityChanged() { root.sync(); }
    }

    PolkitAgent {
        id: polkitAgent
        onAuthenticationRequestStarted: {
            root.interactionAvailable = true;
            root.failed = false;
        }
    }
}
