pragma ComponentBehavior: Bound
import qs.services
import qs.services.dashboard
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import QtQuick
import QtQuick.Layouts
import Quickshell

// Wi-Fi networks as Settings rows. A new secured network opens a password field under its row; Enter joins, a wrong
// password stays there with the reason (DankMaterialShell WifiPasswordModal, end-4 WifiNetworkItem).
// Server safety: whatever drops the current Wi-Fi asks for a second press, because SSH and Remote Desktop ride on it.
Card {
    id: root
    readonly property var names: Network.friendlyWifiNetworks.map(n => n?.ssid ?? "").filter(s => s !== "")
    property string asking: "" // the network whose password field is open
    property string typed: ""
    property string armed: ""
    // the bottom of the last row that fits whole in h: a list that scrolls ends there, not through a row
    function wholeRows(h) {
        let end = 0;
        for (const r of rows.children) if (r.modelData !== undefined && r.y + r.height <= h) end = Math.max(end, r.y + r.height);
        return end > 0 ? end : h;
    }
    readonly property bool joining: joiner.busySsid !== ""
    implicitHeight: rows.implicitHeight
    height: implicitHeight
    visible: root.names.length > 0

    Timer { id: disarm; interval: 5000; onTriggered: root.armed = "" }
    function arm(ssid) { root.armed = ssid; disarm.restart(); }
    function closeField() { root.asking = ""; root.typed = ""; root.armed = ""; }
    function join(ssid, password) {
        if (root.joining) return;
        if (Network.remoteAtRisk && root.armed !== ssid) { root.arm(ssid); return; }
        root.armed = "";
        joiner.join(ssid, password);
    }
    WifiJoiner {
        id: joiner
        onJoined: ssid => { if (root.asking === ssid) root.closeField(); }
        onFailedSsidChanged: { // a saved password that no longer works: ask for the new one
            if (joiner.failedSsid === "" || joiner.reason !== "password") return;
            if (root.asking !== joiner.failedSsid) { root.typed = ""; root.asking = joiner.failedSsid; }
        }
    }

    ColumnLayout {
        id: rows
        width: parent.width
        spacing: 0
        Repeater {
            model: ScriptModel { values: root.names } // by name: a rescan does not rebuild the row being typed in
            delegate: SettingsRow {
                id: row
                required property string modelData
                readonly property var net: Network.friendlyWifiNetworks.find(n => n?.ssid === row.modelData) ?? null
                readonly property bool current: row.net?.active ?? false
                readonly property bool secure: row.net?.isSecure ?? false
                readonly property bool enterprise: (row.net?.security ?? "").includes("802.1X")
                readonly property bool open: root.asking === row.modelData
                readonly property bool busy: joiner.busySsid === row.modelData
                readonly property bool failed: !row.current && joiner.failedSsid === row.modelData
                readonly property bool armedHere: root.armed === row.modelData
                readonly property int s: row.net?.strength ?? 0
                readonly property int minPassword: (row.net?.security ?? "").includes("WEP") ? 5 : 8
                minHeight: 52
                wrapTitle: true
                clickable: true
                showBelow: row.open
                icon: s > 80 ? "signal_wifi_4_bar" : s > 60 ? "network_wifi_3_bar" : s > 40 ? "network_wifi_2_bar" : s > 20 ? "network_wifi_1_bar" : "signal_wifi_0_bar"
                iconColor: row.current ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                subtitleColor: row.armedHere || (row.failed && !row.busy) ? Appearance.colors.colError : row.current ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                title: row.modelData
                subtitle: row.busy ? Translation.tr("Connecting…")
                    : row.armedHere ? (row.current ? Translation.tr("Press again to disconnect. SSH and Remote Desktop will drop.")
                                                   : Translation.tr("Press again to switch. SSH and Remote Desktop will drop."))
                    : row.failed ? (joiner.reason === "password" ? Translation.tr("Wrong password. Try again.")
                                  : joiner.reason === "gone" ? Translation.tr("Out of range now.") : Translation.tr("Couldn't connect. Try again."))
                    : row.current ? (Network.wifiStatus === "portal" ? Translation.tr("Sign in") : Translation.tr("Connected"))
                    : row.enterprise && !joiner.isSaved(row.modelData) ? Translation.tr("Needs a user name (not supported)")
                    : joiner.isSaved(row.modelData) ? Translation.tr("Saved") : ""
                onClicked: {
                    if (root.joining) return;
                    if (row.current && Network.wifiStatus === "portal") {
                        Network.openPublicWifiPortal();
                        Dashboard.hide();
                    } else if (row.current) {
                        if (Network.remoteAtRisk && !row.armedHere) { root.arm(row.modelData); return; }
                        root.armed = "";
                        Network.disconnectWifiNetwork();
                    } else if (row.open) root.closeField();
                    else if (row.secure && !joiner.isSaved(row.modelData)) {
                        if (row.enterprise) return;
                        joiner.clearError();
                        root.typed = "";
                        root.armed = "";
                        root.asking = row.modelData;
                    } else root.join(row.modelData, "");
                }
                MaterialLoadingIndicator { visible: row.busy; loading: visible; implicitSize: 22 }
                MaterialSymbol {
                    visible: !row.busy && (row.secure || row.current)
                    text: row.current ? "check" : "lock"
                    iconSize: 18
                    color: row.current ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                }
                belowContent: RowLayout {
                    Layout.fillWidth: true
                    spacing: Appearance.spacing.s
                    SettingsTextField {
                        id: field
                        Layout.fillWidth: true
                        password: true
                        placeholderText: Translation.tr("Password")
                        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                        enabled: !row.busy
                        readonly property bool shown: row.open
                        onShownChanged: if (shown) { text = root.typed; Qt.callLater(() => field.forceActiveFocus()); } else text = ""
                        onTextEdited: root.typed = text
                        function submit() { if (field.text.length >= row.minPassword) root.join(row.modelData, field.text); }
                        // handled here, so Enter does not also press the row
                        Keys.onReturnPressed: field.submit()
                        Keys.onEnterPressed: field.submit()
                        Keys.onEscapePressed: root.closeField()
                    }
                    SettingsButton {
                        label: row.armedHere ? Translation.tr("Switch") : Translation.tr("Join")
                        suggested: true
                        enabled: !row.busy && field.text.length >= row.minPassword
                        onClicked: field.submit()
                    }
                }
            }
        }
    }
}
