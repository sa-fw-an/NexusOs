import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.request
import qs.modules.settings.components
import qs.modules.ii.bar.dashboard.pickers
import qs.modules.settings.wifiShare
import "../../services/network/NetworkState.js" as State

SettingsPage {
    id: page
    title: Translation.tr("Wi-Fi")

    readonly property var net: Network
    property var saved: []            // [{ name, uuid, active }]
    property var savedSsids: []       // the networks of these profiles: a profile can be called anything
    property bool airplane: false
    property string wifiDevice: ""
    property string errorText: ""
    property string busySsid: ""

    Component.onCompleted: {
        refreshSaved();
        rfkillProc.running = true;
        Network.rescanWifi();
    }
    onLookedAgain: changed.restart()
    Process { // NetworkManager tells of every change; only while the page is on screen
        running: page.visible && (page.Window.window?.visible ?? false)
        command: ["nmcli", "monitor"]
        stdout: SplitParser { onRead: changed.restart() }
    }
    Timer { id: changed; interval: 150; onTriggered: if (savedProc.running || hotspotProc.running || rfkillProc.running) restart(); else { page.refreshSaved(); rfkillProc.running = true; } }

    function refreshSaved() {
        savedProc.ask();
        hotspotProc.ask();
    }

    // The active Wi-Fi connection in access-point mode, if any.
    property var hotspot: null        // { name, uuid }
    Request {
        id: hotspotProc
        command: ["bash", "-c", 'nmcli -t -f UUID,TYPE connection show --active | grep ":802-11-wireless$" | cut -d: -f1 | while read -r u; do [ "$(nmcli -g 802-11-wireless.mode connection show "$u")" = ap ] && { echo "$u"; nmcli -e no -g connection.id connection show "$u"; break; }; done; true']
        environment: ({ LC_ALL: "C.UTF-8" })
        onAnswered: text => {
            const l = text.trim().split("\n");
            page.hotspot = l[0] ? { uuid: l[0], name: l[1] ?? "" } : null;
        }
    }

    function isSaved(ssid) {
        return page.savedSsids.includes(ssid);
    }

    function signalIcon(strength) { return State.signalIcon(strength); } // the same bars as the sign in the bar

    function run(cmd, env, onDone) {
        // nmcli errors are matched as English text ("Secrets were required"): force untranslated output
        runner.act(cmd, (code, out, err) => { if (onDone) onDone(code, out + err); }, Object.assign({ LC_ALL: "C.UTF-8" }, env ?? {}));
    }

    property bool hiddenTry: false // the network of the last try does not show its name
    function connect(ssid, password, hidden) {
        page.errorText = "";
        page.busySsid = ssid;
        page.hiddenTry = !!hidden;
        joiner.join(ssid, password ?? "", !!hidden);
    }
    WifiJoiner { // shared with the Dashboard: the password goes over stdin, never on a command line
        id: joiner
        onJoined: page.joinDone()
        onFailed: (ssid, reason) => {
            page.errorText = reason === "password" ? Translation.tr("Couldn't connect to “%1”. Check the password.").arg(ssid) : Translation.tr("Couldn't connect to “%1”.").arg(ssid);
            if (reason === "password") passwordDialog.ask(ssid, page.hiddenTry);
            page.joinDone();
        }
    }
    function joinDone() {
        page.busySsid = "";
        page.refreshSaved();
    }

    // "Share network" QR (GNOME Settings Share Network). Also callable over IPC for tests:
    // qs -c nexus ipc call settings pageCall shareWifi ""
    function shareWifi() {
        const a = page.net.active;
        if (!a) return "not connected";
        shareDialog.share(a.ssid);
        return "ok";
    }

    function activateSaved(ssid) {
        page.connect(ssid, "", false); // asks for the password when the saved one no longer works
    }

    // joined by itself when it is near, as "Auto-Join" on a Mac
    function setAuto(profile, on) {
        page.run(["nmcli", "connection", "modify", profile.uuid, "connection.autoconnect", on ? "yes" : "no"], {}, code => {
            page.errorText = code === 0 ? "" : Translation.tr("Couldn't change “%1”.").arg(profile.name);
            page.refreshSaved();
        });
    }

    Runner { id: runner }

    Request {
        id: savedProc
        command: ["bash", "-c", `nmcli -t -f NAME,UUID,TYPE,ACTIVE,AUTOCONNECT connection show; echo ---
mapfile -t ids < <(nmcli -t -f UUID,TYPE connection show | sed -n 's/:802-11-wireless$//p')
[ \${#ids[@]} -eq 0 ] || nmcli -e no -g 802-11-wireless.ssid connection show "\${ids[@]}"`]
        environment: ({ LC_ALL: "C.UTF-8" }) // ACTIVE is compared with "yes"
        onAnswered: text => {
            const at = text.indexOf("---\n");
            page.savedSsids = at < 0 ? [] : text.slice(at + 4).split("\n").filter(l => l !== "");
            const saved = text.slice(0, at < 0 ? undefined : at).trim().split("\n").filter(l => l.includes(":802-11-wireless:")).map(l => {
                const p = l.replace(/\\([:\\])/g, (m, c) => c === ":" ? "\u0001" : "\u0002").split(":").map(x => x.replace(/\u0001/g, ":").replace(/\u0002/g, "\\"));
                return { name: p[0], uuid: p[1], active: p[3] === "yes", auto: p[4] === "yes" };
            });
            if (JSON.stringify(saved) !== JSON.stringify(page.saved)) page.saved = saved; // the rows keep the keyboard focus
        }
    }

    Process {
        id: rfkillProc
        command: ["bash", "-c", "rfkill -J 2>/dev/null; nmcli -t -f DEVICE,TYPE device | grep ':wifi$' | head -1"]
        stdout: StdioCollector {
            onStreamFinished: {
                const idx = text.lastIndexOf("}");
                try {
                    const j = JSON.parse(text.slice(0, idx + 1));
                    const devs = j.rfkilldevices ?? [];
                    page.airplane = devs.length > 0 && devs.every(d => d.soft === "blocked");
                } catch (e) {}
                page.wifiDevice = text.slice(idx + 1).trim().split(":")[0];
            }
        }
    }

    Timer { // keep the list fresh while the page is open (and on screen: the hidden window lives 60 s more)
        interval: 20000
        repeat: true
        running: page.net.wifiEnabled && page.visible && (page.Window.window?.visible ?? false)
        onTriggered: {
            Network.rescanWifi();
            page.refreshSaved();
        }
    }

    // ---------------------------------------------------------------- UI
    SettingsGroup {
        SettingsSwitchRow {
            title: Translation.tr("Wi-Fi")
            subtitle: page.airplane ? Translation.tr("Airplane mode is on.") : page.net.active ? (page.net.wifiStatus === "limited" ? Translation.tr("Connected to %1, no internet") : Translation.tr("Connected to %1")).arg(page.net.active.ssid) : (!page.net.known ? Translation.tr("Checking the network…") : page.net.wifiEnabled ? Translation.tr("Not connected") : page.net.available ? Translation.tr("Off") : Translation.tr("NetworkManager isn't running"))
            // also in airplane mode: with no other radio on, turning Wi-Fi off is airplane mode, and this switch is the way back
            checked: page.net.wifiEnabled
            onToggled: v => page.guarded(!v, Translation.tr("Turn Wi-Fi off?"), Translation.tr("Turn off"), () => Network.enableWifi(v, true))
        }
        SettingsSwitchRow {
            title: Translation.tr("Airplane mode")
            subtitle: Translation.tr("Turns off Wi-Fi and Bluetooth.")
            checked: page.airplane
            onToggled: v => page.guarded(v, Translation.tr("Turn airplane mode on?"), Translation.tr("Turn on"), () => page.run(["rfkill", v ? "block" : "unblock", "all"], {}, code => {
                if (code !== 0) page.errorText = v ? Translation.tr("Couldn't turn on airplane mode.") : Translation.tr("Couldn't turn off airplane mode.");
                rfkillProc.running = true;
                Network.update();
            }))
        }
    }

    SettingsGroup {
        visible: page.errorText.length > 0
        SettingsRow {
            title: page.errorText
            subtitle: Translation.tr("Try again, or check that the network is in range.")
            SettingsButton {
                label: Translation.tr("Dismiss")
                onClicked: page.errorText = ""
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Visible networks")
        visible: page.net.wifiEnabled
        // GNOME: a spinner replaces the button: either "Searching…" with a spinner, or Scan; never both
        headerSuffix: [
            MaterialLoadingIndicator {
                visible: page.net.wifiScanning
                loading: visible
                implicitSize: 20
            },
            StyledText {
                visible: page.net.wifiScanning
                text: Translation.tr("Searching…")
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
            },
            SettingsButton {
                visible: !page.net.wifiScanning
                label: Translation.tr("Scan")
                onClicked: Network.rescanWifi()
            }
        ]

        SettingsRow {
            visible: page.net.friendlyWifiNetworks.length === 0
            title: page.net.wifiScanning ? Translation.tr("Looking for networks…") : Translation.tr("No networks found")
        }
        Repeater {
            // ScriptModel keeps the delegate of each access point (same object) across scans and
            // re-sorts, so the row under the pointer keeps its hover instead of being re-created every scan
            model: ScriptModel { values: page.net.friendlyWifiNetworks.filter(n => n.ssid && n.ssid.length > 0) }
            delegate: SettingsRow {
                id: netRow
                required property var modelData
                readonly property bool busy: page.busySsid === modelData.ssid
                title: modelData.ssid
                readonly property bool portal: modelData.active && page.net.wifiStatus === "portal"
                readonly property bool enterprise: !modelData.active && (modelData.security ?? "").includes("802.1X") && !page.isSaved(modelData.ssid)
                subtitle: modelData.active ? page.net.wifiNote : enterprise ? Translation.tr("Needs a user name (not supported)") : busy ? Translation.tr("Connecting…") : page.isSaved(modelData.ssid) ? Translation.tr("Saved") : ""
                clickable: true
                onClicked: {
                    if (netRow.enterprise) return;
                    if (netRow.portal) Network.openPublicWifiPortal();
                    else if (modelData.active) detailsDialog.show(modelData.ssid);
                    else if (page.isSaved(modelData.ssid)) page.guarded(true, Translation.tr("Switch to “%1”?").arg(modelData.ssid), Translation.tr("Switch"), () => page.activateSaved(modelData.ssid), Translation.tr("SSH and Remote Desktop will drop."));
                    else if (modelData.isSecure) passwordDialog.ask(modelData.ssid);
                    else page.guarded(true, Translation.tr("Switch to “%1”?").arg(modelData.ssid), Translation.tr("Switch"), () => page.connect(modelData.ssid, "", false), Translation.tr("SSH and Remote Desktop will drop."));
                }
                MaterialSymbol {
                    visible: netRow.modelData.isSecure
                    text: "lock"
                    iconSize: 18
                    color: Appearance.colors.colSubtext
                }
                MaterialSymbol {
                    text: page.signalIcon(netRow.modelData.strength)
                    iconSize: 20
                    fill: netRow.modelData.active ? 1 : 0
                    color: Appearance.colors.colOnLayer1
                }
                Rectangle { // share the connected network as a QR code (flat button)
                    visible: netRow.modelData.active
                    implicitWidth: shareLabel.implicitWidth + 2 * Appearance.spacing.s
                    implicitHeight: 34
                    radius: Appearance.rounding.verysmall
                    color: shareMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: Translation.tr("Share network")
                    Accessible.onPressAction: page.shareWifi()
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { page.shareWifi(); event.accepted = true; }
                    }
                    Rectangle {
                        anchors.fill: parent
                        visible: parent.activeFocus
                        color: "transparent"
                        radius: parent.radius
                        border.width: 2
                        border.color: Appearance.colors.colPrimary
                    }
                    Row {
                        id: shareLabel
                        anchors.centerIn: parent
                        spacing: Appearance.spacing.xs
                        MaterialSymbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "qr_code_2"
                            iconSize: 20
                            color: Appearance.colors.colOnLayer1
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Translation.tr("Share")
                            color: Appearance.colors.colOnLayer1
                            font.pixelSize: Appearance.font.pixelSize.small
                        }
                    }
                    MouseArea {
                        id: shareMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: page.shareWifi()
                    }
                    StyledToolTip {
                        extraVisibleCondition: shareMouse.containsMouse
                        text: Translation.tr("Share network")
                    }
                }
                MaterialSymbol {
                    visible: netRow.modelData.active
                    text: "settings"
                    iconSize: 18
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }

    SettingsGroup {
        SettingsRow {
            title: Translation.tr("Connect to hidden network…")
            clickable: true
            showChevron: true
            enabled: page.net.wifiEnabled
            onClicked: hiddenDialog.open()
        }
        SettingsRow {
            title: Translation.tr("Saved networks")
            subtitle: page.saved.length === 1 ? Translation.tr("1 network") : Translation.tr("%1 networks").arg(page.saved.length)
            clickable: true
            showChevron: true
            onClicked: savedDialog.open()
        }
        SettingsRow {
            visible: !page.hotspot
            title: Translation.tr("Turn on Wi-Fi hotspot…")
            subtitle: Translation.tr("Share this laptop's connection with other devices.")
            clickable: true
            showChevron: true
            enabled: page.net.wifiEnabled
            onClicked: hotspotDialog.open()
        }
        SettingsRow {
            visible: !!page.hotspot
            icon: "wifi_tethering"
            title: Translation.tr("Hotspot on")
            subtitle: Translation.tr("Other devices can join “%1”.").arg(page.hotspot?.name ?? "")
            SettingsButton {
                label: Translation.tr("Turn off")
                destructive: true
                onClicked: page.run(["nmcli", "connection", "down", "uuid", page.hotspot.uuid], {}, code => {
                    if (code !== 0) page.errorText = Translation.tr("Couldn't turn off the hotspot.");
                    page.refreshSaved();
                    Network.update();
                })
            }
        }
    }

    Process { // the password goes over stdin (hotspot.sh)
        id: hotspotStart
        property string secret: ""
        function start(ssid, password) {
            if (hotspotStart.running) return;
            page.errorText = "";
            hotspotStart.secret = password;
            hotspotStart.environment = { SSID: ssid };
            hotspotStart.stdinEnabled = true;
            hotspotStart.running = true;
        }
        command: ["bash", Quickshell.shellPath("modules/ii/bar/dashboard/pickers/hotspot.sh")]
        onStarted: { hotspotStart.write(hotspotStart.secret + "\n"); hotspotStart.secret = ""; hotspotStart.stdinEnabled = false; }
        onExited: code => {
            if (code !== 0) page.errorText = Translation.tr("Couldn't start the hotspot.");
            page.refreshSaved();
            Network.update();
        }
    }

    // ---------------------------------------------------------------- dialogs
    // what cuts the current connection asks first, unless nobody can be cut off (Network.remoteAtRisk)
    function guarded(cuts, title, label, act, text) {
        if (!cuts || !Network.remoteAtRisk) { act(); return; }
        dropDialog.act = act;
        dropDialog.label = label;
        dropDialog.title = title;
        dropDialog.description = text ?? Network.dropText;
        dropDialog.open();
    }
    SettingsDialog {
        id: dropDialog
        property var act: null
        property string label: ""
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: dropDialog.close() },
            SettingsButton { label: dropDialog.label; destructive: true; onClicked: { dropDialog.close(); dropDialog.act?.(); } }
        ]
    }
    SettingsDialog {
        id: passwordDialog
        property string ssid: ""
        property bool hidden: false
        readonly property int least: (page.net.friendlyWifiNetworks.find(n => n?.ssid === passwordDialog.ssid)?.security ?? "").includes("WEP") ? 5 : 8
        function ask(s, hidden) {
            passwordDialog.ssid = s;
            passwordDialog.hidden = !!hidden;
            pwField.text = "";
            passwordDialog.open();
        }
        title: Translation.tr("Authentication required")
        description: Translation.tr("Enter the password for “%1”.").arg(ssid) + (Network.remoteAtRisk ? " " + Translation.tr("SSH and Remote Desktop will drop when it connects.") : "")
        onOpened: pwField.forceActiveFocus()
        SettingsTextField {
            id: pwField
            Layout.fillWidth: true
            placeholderText: Translation.tr("Password")
            echoMode: showPw.checked ? TextInput.Normal : TextInput.Password
            wrapMode: TextEdit.NoWrap
            onAccepted: if (connectBtn.enabled) connectBtn.clicked()
        }
        SettingsSwitchRow {
            id: showPw
            title: Translation.tr("Show password")
            minHeight: 40
            onToggled: v => checked = v
        }
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: passwordDialog.close() },
            SettingsButton {
                id: connectBtn
                label: Translation.tr("Connect")
                suggested: true
                enabled: pwField.text.length >= passwordDialog.least
                onClicked: {
                    page.connect(passwordDialog.ssid, pwField.text, passwordDialog.hidden);
                    passwordDialog.close();
                }
            }
        ]
    }

    SettingsDialog {
        id: hiddenDialog
        title: Translation.tr("Hidden network")
        description: Translation.tr("Connect to a network that doesn't show its name.") + (Network.remoteAtRisk ? " " + Translation.tr("SSH and Remote Desktop will drop when it connects.") : "")
        onOpened: {
            hiddenSsid.text = "";
            hiddenPw.text = "";
            hiddenSsid.forceActiveFocus();
        }
        SettingsTextField {
            id: hiddenSsid
            Layout.fillWidth: true
            placeholderText: Translation.tr("Network name")
            wrapMode: TextEdit.NoWrap
            onAccepted: hiddenPw.forceActiveFocus()
        }
        SettingsTextField {
            id: hiddenPw
            onAccepted: if (hiddenConnect.enabled) hiddenConnect.clicked()
            Layout.fillWidth: true
            placeholderText: Translation.tr("Password (leave empty for open networks)")
            password: true
            wrapMode: TextEdit.NoWrap
        }
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: hiddenDialog.close() },
            SettingsButton {
                id: hiddenConnect
                label: Translation.tr("Connect")
                suggested: true
                enabled: hiddenSsid.text.length > 0 && (hiddenPw.text.length === 0 || hiddenPw.text.length >= 8)
                onClicked: {
                    page.connect(hiddenSsid.text, hiddenPw.text, true);
                    hiddenDialog.close();
                }
            }
        ]
    }

    SettingsDialog {
        id: savedDialog
        title: Translation.tr("Saved networks")
        width: 480
        onOpened: page.refreshSaved()
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Math.min(savedCol.implicitHeight, 320)
            radius: Appearance.rounding.verysmall
            color: Appearance.m3colors.m3surfaceContainer
            clip: true
            Flickable {
                anchors.fill: parent
                contentHeight: savedCol.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                ColumnLayout {
                    id: savedCol
                    width: parent.width
                    spacing: 0
                    SettingsRow {
                        visible: page.saved.length === 0
                        title: Translation.tr("No saved networks")
                    }
                    Repeater {
                        model: page.saved
                        delegate: SettingsSwitchRow {
                            required property var modelData
                            title: modelData.name
                            subtitle: [modelData.active ? page.net.wifiNote : "", modelData.auto ? Translation.tr("Connects automatically") : Translation.tr("Connects only when you choose it")].filter(t => t !== "").join(" · ")
                            checked: modelData.auto
                            onToggled: v => page.setAuto(modelData, v)
                            SettingsButton {
                                label: Translation.tr("Forget")
                                destructive: true
                                enabled: !modelData.active
                                onClicked: forgetDialog.ask(modelData)
                            }
                        }
                    }
                }
            }
        }
        StyledText {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: Translation.tr("The network you're connected to can be forgotten after you disconnect from it.")
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colSubtext
        }
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Done"); suggested: true; onClicked: savedDialog.close() }
        ]
    }

    SettingsDialog {
        id: forgetDialog
        property var network: null
        function ask(n) { forgetDialog.network = n; forgetDialog.open(); }
        title: Translation.tr("Forget “%1”?").arg(forgetDialog.network?.name ?? "")
        description: Translation.tr("Its password is deleted. To use it again you will have to enter it again.")
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: forgetDialog.close() },
            SettingsButton {
                label: Translation.tr("Forget")
                destructive: true
                onClicked: {
                    const n = forgetDialog.network;
                    forgetDialog.close();
                    page.run(["nmcli", "connection", "delete", "uuid", n.uuid], {}, code => {
                        page.refreshSaved();
                        if (code === 0) return;
                        savedDialog.close();
                        page.errorText = Translation.tr("“%1” was not forgotten.").arg(n.name);
                    });
                }
            }
        ]
    }

    SettingsDialog {
        id: detailsDialog
        readonly property var profile: page.saved.find(s => s.active) ?? null
        property string ssid: ""
        property var details: ({})
        function show(s) {
            detailsDialog.ssid = s;
            detailsDialog.details = {};
            detailsProc.ask();
            detailsDialog.open();
        }
        title: ssid
        width: 480
        Request {
            id: detailsProc
            command: ["nmcli", "-t", "-f", "IP4.ADDRESS,IP4.GATEWAY,IP4.DNS,IP6.ADDRESS,GENERAL.HWADDR", "device", "show", page.wifiDevice || "wlan0"]
            environment: ({ LC_ALL: "C.UTF-8" })
            onAnswered: text => {
                const d = {};
                for (const line of text.trim().split("\n")) {
                    const i = line.indexOf(":");
                    const k = line.slice(0, i).replace(/\[\d+\]/, "");
                    const v = line.slice(i + 1).replace(/\\:/g, ":");
                    if (d[k] === undefined) d[k] = v;
                    else if (k === "IP4.DNS") d[k] += ", " + v;
                }
                detailsDialog.details = d;
            }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: detCol.implicitHeight
            radius: Appearance.rounding.verysmall
            color: Appearance.m3colors.m3surfaceContainer
            ColumnLayout {
                id: detCol
                width: parent.width
                spacing: 0
                Repeater {
                    model: [
                        { k: Translation.tr("IPv4 address"), v: (detailsDialog.details["IP4.ADDRESS"] ?? "").replace(/\/\d+$/, "") },
                        { k: Translation.tr("Gateway"), v: detailsDialog.details["IP4.GATEWAY"] ?? "" },
                        { k: Translation.tr("DNS"), v: detailsDialog.details["IP4.DNS"] ?? "" },
                        { k: Translation.tr("IPv6 address"), v: (detailsDialog.details["IP6.ADDRESS"] ?? "").replace(/\/\d+$/, "") },
                        { k: Translation.tr("Hardware address"), v: detailsDialog.details["GENERAL.HWADDR"] ?? "" }
                    ].filter(x => x.v)
                    delegate: SettingsRow {
                        required property var modelData
                        minHeight: 44
                        title: modelData.k
                        StyledText {
                            text: modelData.v
                            Layout.maximumWidth: 280 // long IPv6 / multi-DNS values elide in the middle instead of overflowing the dialog
                            elide: Text.ElideMiddle
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
            }
        }
        SettingsSwitchRow {
            visible: detailsDialog.profile !== null
            title: Translation.tr("Connect automatically")
            subtitle: Translation.tr("Joins this network by itself when it is near.")
            checked: detailsDialog.profile?.auto ?? false
            onToggled: v => page.setAuto(detailsDialog.profile, v)
        }
        DnsRows {
            visible: detailsDialog.profile !== null
            profile: detailsDialog.visible ? detailsDialog.profile?.uuid ?? "" : ""
            device: page.wifiDevice
        }
        buttons: [
            SettingsButton {
                label: Translation.tr("Disconnect")
                onClicked: {
                    const ssid = detailsDialog.ssid;
                    detailsDialog.close();
                    page.guarded(true, Translation.tr("Disconnect from “%1”?").arg(ssid), Translation.tr("Disconnect"), () => Network.disconnectWifiNetwork());
                }
            },
            SettingsButton {
                label: Translation.tr("Share")
                onClicked: {
                    detailsDialog.close();
                    shareDialog.share(detailsDialog.ssid);
                }
            },
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Done"); suggested: true; onClicked: detailsDialog.close() }
        ]
    }

    WifiShareDialog {
        id: shareDialog
    }

    SettingsDialog {
        id: hotspotDialog
        title: Translation.tr("Wi-Fi hotspot")
        description: Translation.tr("Other devices can connect to this laptop. Turning on the hotspot disconnects you from your current Wi-Fi network.") + (Network.remoteAtRisk ? " " + Translation.tr("SSH and Remote Desktop will drop.") : "")
        onOpened: {
            hsName.text = "NexusOS hotspot";
            hsPw.text = "";
        }
        SettingsTextField {
            id: hsName
            Layout.fillWidth: true
            placeholderText: Translation.tr("Network name")
            wrapMode: TextEdit.NoWrap
            onAccepted: hsPw.forceActiveFocus()
        }
        SettingsTextField {
            id: hsPw
            onAccepted: if (hsStart.enabled) hsStart.clicked()
            Layout.fillWidth: true
            placeholderText: Translation.tr("Password (at least 8 characters)")
            password: true
            wrapMode: TextEdit.NoWrap
        }
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: hotspotDialog.close() },
            SettingsButton {
                id: hsStart
                label: Translation.tr("Turn on")
                suggested: true
                enabled: hsName.text.length > 0 && hsPw.text.length >= 8
                onClicked: {
                    hotspotStart.start(hsName.text, hsPw.text);
                    hsPw.text = "";
                    hotspotDialog.close();
                }
            }
        ]
    }
}
