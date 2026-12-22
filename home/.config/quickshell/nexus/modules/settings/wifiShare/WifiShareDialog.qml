import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components

// "Share network" (gap-wifi-qr): a QR code a phone camera can join from, plus the name and password in clear.
// Reference: GNOME Settings Wi-Fi "Share Network" dialog (panels/network/net-device-wifi.c + cc-qr-code.c:
// payload "WIFI:S:<ssid>;T:<WPA|SAE|WEP|nopass>;P:<psk>;H:true;;" with \ ; , : " escaped, password shown under
// the code) and KDE plasma-nm "Share" QR. Rendering: libqrencode's CLI (`qrencode -t SVG`), payload on stdin.
// The SVG holds the password, so it lives in $XDG_RUNTIME_DIR (RAM, user-only) and is deleted on close.
SettingsDialog {
    id: root
    property string ssid: ""
    property string connName: ""
    property string security: ""   // WPA | SAE | WEP | nopass
    property string psk: ""
    property bool hidden: false
    property string error: ""
    property int stamp: 0
    readonly property string svgPath: `${Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"}/nexus-wifi-qr.svg`

    function esc(s) { return (s ?? "").replace(/([\\;,:"])/g, "\\$1"); }
    readonly property string payload: `WIFI:S:${esc(root.ssid)};T:${root.security || "nopass"};${root.security !== "nopass" ? `P:${esc(root.psk)};` : ""}${root.hidden ? "H:true;" : ""};`

    function share(s) {
        root.ssid = s ?? "";
        root.connName = ""; root.psk = ""; root.security = ""; root.error = ""; root.hidden = false;
        root.stamp = 0;
        secretsProc.running = false;
        secretsProc.running = true;
        root.open();
    }

    title: Translation.tr("Share network")
    description: Translation.tr("Scan with a phone camera to join “%1”.").arg(root.ssid)
    width: 420
    onClosed: {
        root.psk = "";
        Quickshell.execDetached(["rm", "-f", root.svgPath]);
    }
    // closing the whole Settings window destroys the dialog without onClosed: remove the SVG (it holds the password) then too
    Component.onDestruction: Quickshell.execDetached(["rm", "-f", root.svgPath])

    // active Wi-Fi connection -> name, key-mgmt, psk (nmcli -s shows the secret), hidden flag
    Process {
        id: secretsProc
        environment: ({ SSID: root.ssid, LC_ALL: "C.UTF-8" }) // 802-11-wireless.hidden is compared with "yes"
        command: ["bash", "-c", `c=$(nmcli -t -f NAME,TYPE,ACTIVE connection show --active | awk -F: '$2=="802-11-wireless"{print $1; exit}')
[ -n "$c" ] || exit 2
printf '%s\\n' "$c"
nmcli -s -g 802-11-wireless-security.key-mgmt,802-11-wireless.hidden,802-11-wireless-security.psk,802-11-wireless-security.wep-key0 connection show "$c"`]
        stdout: StdioCollector {
            id: secOut
        }
        onExited: code => {
            if (code !== 0) { root.error = Translation.tr("No Wi-Fi network is connected."); return; }
            const l = secOut.text.split("\n");
            root.connName = l[0] ?? "";
            const km = (l[1] ?? "").trim();
            root.hidden = (l[2] ?? "").trim() === "yes";
            root.security = km === "sae" ? "SAE" : km.startsWith("wpa") ? "WPA" : km === "none" && (l[4] ?? "").length ? "WEP" : km === "" ? "nopass" : "WPA";
            root.psk = root.security === "WEP" ? (l[4] ?? "") : (l[3] ?? "");
            if (root.security !== "nopass" && root.psk === "") { // polkit refused (not a local session) or agent-owned secret
                root.error = Translation.tr("Couldn't read the saved password for this network.");
                return;
            }
            qrProc.running = false;
            qrProc.running = true;
        }
    }
    Process {
        id: qrProc
        environment: ({ PAYLOAD: root.payload, OUT: root.svgPath })
        command: ["bash", "-c", 'umask 077; printf "%s" "$PAYLOAD" | qrencode -t SVG -m 0 -l M -o "$OUT"']
        onExited: code => {
            if (code === 0) root.stamp = Date.now();
            else root.error = Translation.tr("Couldn't draw the code (is qrencode installed?).");
        }
    }

    Rectangle { // the code: black on white with a quiet zone, so it scans in dark mode too
        Layout.alignment: Qt.AlignHCenter
        implicitWidth: 232
        implicitHeight: 232
        radius: Appearance.rounding.verysmall
        color: "white"
        Accessible.role: Accessible.Graphic
        Accessible.name: Translation.tr("QR code for the Wi-Fi network %1").arg(root.ssid)
        Image {
            anchors.fill: parent
            anchors.margins: 16
            visible: root.stamp > 0
            source: root.stamp > 0 ? `file://${root.svgPath}?${root.stamp}` : ""
            sourceSize: Qt.size(400, 400)
            fillMode: Image.PreserveAspectFit
            smooth: false
            cache: false
            asynchronous: true
        }
        StyledText {
            anchors.centerIn: parent
            width: parent.width - 32
            visible: root.stamp === 0
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: root.error || Translation.tr("Preparing…")
            color: "#444444"
            font.pixelSize: Appearance.font.pixelSize.small
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: rows.implicitHeight
        radius: Appearance.rounding.verysmall
        color: Appearance.m3colors.m3surfaceContainer
        ColumnLayout {
            id: rows
            width: parent.width
            spacing: 0
            Repeater {
                model: [
                    { k: Translation.tr("Network name"), v: root.ssid },
                    { k: Translation.tr("Password"), v: root.security === "nopass" ? Translation.tr("None (open network)") : root.psk },
                    { k: Translation.tr("Security"), v: root.security === "SAE" ? "WPA3" : root.security === "WPA" ? "WPA/WPA2" : root.security === "WEP" ? "WEP" : root.security === "nopass" ? Translation.tr("Open") : "" }
                ].filter(x => x.v)
                delegate: SettingsRow {
                    required property var modelData
                    minHeight: 44
                    title: modelData.k
                    TextEdit { // selectable, never masked (user data stays visible)
                        text: modelData.v
                        readOnly: true
                        selectByMouse: true
                        font.family: Appearance.font.family.main
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnLayer1
                        selectionColor: Appearance.colors.colPrimaryContainer
                        selectedTextColor: Appearance.colors.colOnPrimaryContainer
                        Accessible.role: Accessible.StaticText
                        Accessible.name: `${modelData.k}: ${modelData.v}`
                    }
                }
            }
        }
    }

    buttons: [
        SettingsButton {
            label: Translation.tr("Copy password")
            visible: root.psk.length > 0
            Accessible.name: Translation.tr("Copy the Wi-Fi password")
            onClicked: Quickshell.clipboardText = root.psk
        },
        Item { Layout.fillWidth: true },
        SettingsButton {
            label: Translation.tr("Done")
            suggested: true
            Accessible.name: Translation.tr("Close")
            onClicked: root.close()
        }
    ]
}
