pragma ComponentBehavior: Bound
import qs.modules.common
import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.services
import qs.modules.common.widgets
import qs.modules.common.request
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Network")

    property var wired: []     // [{ device, state, connection }]
    property var vpns: []      // [{ name, uuid, type, active }]
    property string proxyMode: "none"
    property string proxyHost: ""
    property int proxyPort: 0
    property string proxyUrl: "" // the saved autoconfig URL
    property string message: ""

    Component.onCompleted: refresh()
    onLookedAgain: refresh()
    Process { // NetworkManager tells of every change; only while the page is on screen
        running: page.visible && (page.Window.window?.visible ?? false)
        command: ["nmcli", "monitor"]
        stdout: SplitParser { onRead: changed.restart() }
    }
    Timer { id: changed; interval: 150; onTriggered: if (devProc.busy) restart(); else devProc.ask() }

    function refresh() {
        devProc.ask();
        proxyProc.ask();
    }

    function run(cmd, onDone) {
        runner.act(cmd, (code, out, err) => { if (onDone) onDone(code, err); }, { LC_ALL: "C.UTF-8" }); // untranslated nmcli output
    }

    function wiredDone(code, on, dev) {
        page.message = code === 0 ? "" : (on ? Translation.tr("Couldn't connect “%1”.") : Translation.tr("Couldn't disconnect “%1”.")).arg(dev.connection || dev.device);
        page.refresh();
    }

    Runner { id: runner }

    function split(line) {
        return line.replace(/\\\\/g, "\u0002").replace(/\\:/g, "\u0001").split(":").map(x => x.replace(/\u0001/g, ":").replace(/\u0002/g, "\\"));
    }

    Request {
        id: devProc
        command: ["bash", "-c", "nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device; echo ---; nmcli -t -f NAME,UUID,TYPE,ACTIVE connection show"]
        environment: ({ LC_ALL: "C.UTF-8" }) // ACTIVE "yes" and the states are compared as English text
        onAnswered: text => {
            const [devs, cons] = text.split("---\n");
            const wired = devs.trim().split("\n").map(page.split).filter(p => p[1] === "ethernet")
                .map(p => ({ device: p[0], state: p[2], connection: p[3] }));
            const vpns = (cons ?? "").trim().split("\n").map(page.split).filter(p => p[2] === "vpn" || p[2] === "wireguard")
                .map(p => ({ name: p[0], uuid: p[1], type: p[2], active: p[3] === "yes" }));
            // the rows keep the keyboard focus when nothing changed
            if (JSON.stringify(wired) !== JSON.stringify(page.wired)) page.wired = wired;
            if (JSON.stringify(vpns) !== JSON.stringify(page.vpns)) page.vpns = vpns;
        }
    }

    Request {
        id: proxyProc
        command: ["bash", "-c", "gsettings get org.gnome.system.proxy mode; gsettings get org.gnome.system.proxy.http host; gsettings get org.gnome.system.proxy.http port; gsettings get org.gnome.system.proxy autoconfig-url"]
        onAnswered: text => {
            const l = text.trim().split("\n").map(s => s.replace(/^'(.*)'$|^"(.*)"$/, (m, a, b) => a ?? b)); // "…" when the text holds a '
            page.proxyMode = l[0] || "none";
            page.proxyHost = l[1] ?? "";
            page.proxyPort = Number(l[2] ?? 0);
            page.proxyUrl = l[3] ?? "";
        }
    }
    function setProxy(key, value) {
        page.run(["gsettings", "set", "org.gnome.system.proxy" + key[0], key[1], value], code => {
            if (code === 0) return;
            page.message = Translation.tr("The proxy settings couldn't be saved.");
            proxyProc.ask();
        });
    }

    SettingsGroup {
        title: Translation.tr("Wired")
        SettingsRow {
            visible: page.wired.length === 0
            title: Network.available ? Translation.tr("No wired adapter") : Translation.tr("NetworkManager isn't running")
            subtitle: Network.available ? Translation.tr("Plug in a USB Ethernet adapter to use a cable connection.") : Translation.tr("Another program manages the network. These settings need NetworkManager.")
        }
        Repeater {
            model: page.wired
            delegate: SettingsSwitchRow {
                required property var modelData
                title: modelData.connection || modelData.device
                // nmcli also says "connected (externally)" and "connecting (getting IP configuration)"
                readonly property bool connecting: modelData.state.startsWith("connecting")
                subtitle: connecting ? Translation.tr("Connecting…") : modelData.state.startsWith("connected") ? (Network.ethernet && Network.noInternet ? Translation.tr("Connected, no internet") : Translation.tr("Connected")) : modelData.state === "unavailable" ? Translation.tr("Cable unplugged") : Translation.tr("Disconnected")
                enabled: modelData.state !== "unavailable"
                checked: connecting || modelData.state.startsWith("connected")
                onToggled: v => {
                    if (!v && !Network.active) confirmWired.ask(modelData);
                    else page.run(["nmcli", "device", v ? "connect" : "disconnect", modelData.device], code => page.wiredDone(code, v, modelData));
                }
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("VPN")
        // Import lives in a row inside the card (it floated on the group title's baseline)
        SettingsRow {
            visible: page.vpns.length === 0
            title: Translation.tr("No VPN set up")
            subtitle: Translation.tr("Import an OpenVPN (.ovpn) or WireGuard (.conf) file.")
            SettingsButton {
                label: Translation.tr("Import…")
                onClicked: vpnFile.open()
            }
        }
        Repeater {
            model: page.vpns
            // an imported VPN could not be removed here (GNOME: "Remove Connection"); Remove asks first
            delegate: SettingsRow {
                id: vpnRow
                required property var modelData
                title: modelData.name
                subtitle: modelData.type === "wireguard" ? Translation.tr("WireGuard") : Translation.tr("VPN")
                SettingsButton {
                    label: Translation.tr("Remove")
                    onClicked: confirmVpnRemove.ask(vpnRow.modelData)
                }
                StyledSwitch {
                    checked: vpnRow.modelData.active
                    onClicked: vpnRow.toggleVpn(checked)
                }
                function toggleVpn(v) {
                    const modelData = vpnRow.modelData;
                    page.run(["nmcli", "connection", v ? "up" : "down", "uuid", modelData.uuid], (code, err) => {
                        if (code !== 0) page.message = (v ? Translation.tr("Couldn't connect “%1”.") : Translation.tr("Couldn't disconnect “%1”.")).arg(modelData.name);
                        page.refresh();
                    });
                }
            }
        }
        SettingsRow {
            visible: page.vpns.length > 0
            title: Translation.tr("Add a VPN")
            subtitle: Translation.tr("Import an OpenVPN (.ovpn) or WireGuard (.conf) file.")
            SettingsButton {
                label: Translation.tr("Import…")
                onClicked: vpnFile.open()
            }
        }
    }

    SettingsGroup {
        visible: page.message.length > 0
        SettingsRow {
            title: page.message
            SettingsButton { label: Translation.tr("Dismiss"); onClicked: page.message = "" }
        }
    }

    SettingsGroup {
        title: Translation.tr("Proxy")
        description: Translation.tr("Used by apps that follow the system proxy setting.")
        SettingsRow {
            title: Translation.tr("Network proxy")
            SettingsSegmented {
                options: [{ label: Translation.tr("Off"), value: "none" }, { label: Translation.tr("Manual"), value: "manual" }, { label: Translation.tr("Automatic"), value: "auto" }]
                currentValue: page.proxyMode
                onSelected: v => {
                    page.proxyMode = v;
                    page.setProxy(["", "mode"], v);
                }
            }
        }
        SettingsRow {
            visible: page.proxyMode === "manual"
            title: Translation.tr("HTTP and HTTPS proxy")
            belowContent: RowLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.s
                SettingsTextField {
                    id: hostField
                    onAccepted: applyProxy.clicked()
                    Layout.fillWidth: true
                    placeholderText: Translation.tr("Host")
                    text: page.proxyHost
                    wrapMode: TextEdit.NoWrap
                }
                SettingsTextField {
                    id: portField
                    onAccepted: applyProxy.clicked()
                    Layout.preferredWidth: 110
                    placeholderText: Translation.tr("Port")
                    text: page.proxyPort > 0 ? `${page.proxyPort}` : ""
                    inputMethodHints: Qt.ImhDigitsOnly
                    validator: IntValidator { bottom: 0; top: 65535 }
                    wrapMode: TextEdit.NoWrap
                }
                SettingsButton {
                    id: applyProxy
                    label: Translation.tr("Apply")
                    onClicked: {
                        // often pasted as an address: the setting takes the host alone
                        const [, host, typed] = /^(?:\w+:\/\/)?(\[[^\]]*\]|[^\/:]*(?:(?::[^\/:]*){2,})?)(?::(\d+))?\/*$/.exec(hostField.text.trim()) ?? ["", hostField.text.trim()];
                        const port = Number(typed ?? portField.text) || 0;
                        for (const scheme of ["http", "https"]) {
                            page.setProxy([`.${scheme}`, "host"], host);
                            page.setProxy([`.${scheme}`, "port"], `${port}`);
                        }
                        page.proxyHost = host;
                        page.proxyPort = port;
                        hostField.text = host;
                        if (typed) portField.text = typed;
                    }
                }
            }
        }
        SettingsRow {
            visible: page.proxyMode === "auto"
            title: Translation.tr("Configuration URL")
            belowContent: SettingsTextField {
                Layout.fillWidth: true
                placeholderText: Translation.tr("https://example.com/proxy.pac")
                text: page.proxyUrl
                wrapMode: TextEdit.NoWrap
                onEditingFinished: {
                    page.proxyUrl = text.trim();
                    page.setProxy(["", "autoconfig-url"], text.trim());
                }
            }
        }
    }

    SettingsDialog { // the cable is the only connection: disconnecting it cuts whoever is far away
        id: confirmWired
        property var device: null
        function ask(d) { confirmWired.device = d; confirmWired.open(); }
        title: Translation.tr("Disconnect the cable connection?")
        description: Network.dropText
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: confirmWired.close() },
            SettingsButton {
                label: Translation.tr("Disconnect")
                destructive: true
                onClicked: { confirmWired.close(); page.run(["nmcli", "device", "disconnect", confirmWired.device.device], code => page.wiredDone(code, false, confirmWired.device)); }
            }
        ]
    }
    SettingsDialog {
        id: confirmVpnRemove
        property var vpn: null
        function ask(v) {
            confirmVpnRemove.vpn = v;
            confirmVpnRemove.open();
        }
        title: Translation.tr("Remove %1?").arg(confirmVpnRemove.vpn?.name ?? "")
        description: Translation.tr("The VPN's settings are deleted. Import the file again to use it later.")
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: confirmVpnRemove.close() },
            SettingsButton {
                label: Translation.tr("Remove")
                destructive: true
                onClicked: {
                    const v = confirmVpnRemove.vpn;
                    confirmVpnRemove.close();
                    if (!v) return;
                    page.run(["nmcli", "connection", "delete", "uuid", v.uuid], code => {
                        if (code !== 0) page.message = Translation.tr("Couldn't remove “%1”.").arg(v.name);
                        page.refresh();
                    });
                }
            }
        ]
    }

    FilePicker {
        id: vpnFile
        title: Translation.tr("Import VPN configuration")
        filters: ["VPN files:*.ovpn;*.conf", "All files:*"]
        // many providers name their OpenVPN files .conf too, so the file itself says what it is
        onAccepted: path => runner.run(["grep", "-qi", "^[[:space:]]*\\[Interface\\]", "--", path], found => {
            const type = found === 0 ? "wireguard" : "openvpn";
            page.run(["nmcli", "connection", "import", "type", type, "file", path], (code, err) => {
                page.message = code === 0 ? Translation.tr("VPN imported.") : (type === "openvpn" ? Translation.tr("Couldn't import the file. The OpenVPN plugin may be missing.") : /^[a-zA-Z0-9_=+.-]{1,15}\.conf$/.test(path.split("/").pop()) ? Translation.tr("Couldn't import the file.")
                    : Translation.tr("Couldn't import the file. Its name becomes the name of the connection: at most 15 letters or digits, then .conf."));
                page.refresh();
            });
        })
    }
}
