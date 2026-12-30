import qs.services
import qs.modules.common
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.settings.components
import qs.modules.common.act

SettingsPage {
    id: page
    title: Translation.tr("Sharing")

    property string hostname: ""
    property bool sshActive: false
    property string sshUnit: "sshd" // Debian and Ubuntu call it ssh; the other name is a link there, and the socket has only this one
    property bool sshInstalled: true
    property bool sshSocket: false // Ubuntu: a socket unit waits for the first login and starts the service then
    property string ip: ""
    property string message: ""
    // kept terminals (nexus-keep: tmux for interactive SSH logins)
    property bool keepInstalled: false
    property bool keepAvailable: false
    property bool keepOn: false
    readonly property string keepCommand: `ssh -t ${Quickshell.env("USER")}@${page.ip || page.hostname} .local/bin/nexus-keep`
    property string nameMessage: ""
    // Remote desktop (nexus-rdp user service)
    readonly property string rdpBin: Quickshell.env("HOME") + "/.local/bin/"
    property bool rdpInstalled: false
    property bool rdpActive: false
    property bool rdpHasPassword: false
    property string rdpMessage: ""
    readonly property string tunnelHost: Config.options.sharing.rdpTunnelHostname.trim()
    readonly property string tunnelCommand: `cloudflared access rdp --hostname ${page.tunnelHost} --url rdp://localhost:13389`

    property bool sendInstalled: false
    Runner { id: runner }
    function refresh() {
        runner.run(["bash", "-c", "hostnamectl --static; u=sshd; [ \"$(systemctl show -p LoadState --value sshd)\" = loaded ] || u=ssh; u=$(systemctl show -p Id --value $u); u=${u%.service}; echo \"$u $(systemctl show -p LoadState --value $u)\"; [ \"$(systemctl show -p LoadState --value $u.socket)\" = loaded ] && s=$u.socket || s=; systemctl is-active $u $s | grep -qx active && echo active || echo off; echo \"$s\"; "
            // the address of a network card, not the one of Docker's bridge; without one, where the way out begins (a bridge, a bond)
            + "a=$(ip -4 -o addr show scope global | while read -r _ i _ a _; do [ ! -e \"/sys/class/net/$i/device\" ] || echo \"${a%/*}\"; done | head -1); [ -n \"$a\" ] || a=$(ip -4 -o route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \\([0-9.]*\\).*/\\1/p'); echo \"$a\""], (c, out) => {
            const l = out.split("\n");
            page.hostname = l[0].trim();
            const [unit, load] = (l[1] ?? "").trim().split(" ");
            page.sshInstalled = load === "loaded";
            if (page.sshInstalled) page.sshUnit = unit;
            page.sshActive = (l[2] ?? "").trim() === "active";
            page.sshSocket = (l[3] ?? "").trim().length > 0;
            page.ip = (l[4] ?? "").trim();
        });
    }
    readonly property Timer sendCheck: Timer {
        interval: 0; running: true
        onTriggered: runner.run(["sh", "-c", "command -v localsend"], code => page.sendInstalled = code === 0)
    }
    function refreshKeep() {
        runner.run(["bash", "-c", "command -v tmux >/dev/null && echo yes || echo no; test -x \"$1\" && \"$1\" --status", "x", page.rdpBin + "nexus-keep"], (c, out) => {
            const l = out.split("\n");
            page.keepAvailable = l[0].trim() === "yes";
            page.keepInstalled = c === 0;
            page.keepOn = (l[1] ?? "").trim() === "on";
        });
    }
    function setRdp(on) {
        runner.run(["systemctl", "--user", on ? "enable" : "disable", "--now", "nexus-rdp"], code => {
            page.rdpMessage = code === 0 ? "" : (on ? Translation.tr("Remote desktop couldn't be turned on.") : Translation.tr("Remote desktop couldn't be turned off."));
            page.refreshRdp();
        });
    }
    property bool rdpSaving: false
    function saveRdpPassword() {
        if (page.rdpSaving) return;
        const pw = rdpPw.text;
        // the same limits as in nexus-rdp-passwd; a password that is set already keeps working
        if (Array.from(pw).length < 8) { page.rdpMessage = Translation.tr("The new password needs at least 8 characters."); return; }
        if (encodeURIComponent(pw).replace(/%../g, "x").length > 254) { page.rdpMessage = Translation.tr("The new password is too long."); return; }
        page.rdpSaving = true;
        runner.run([page.rdpBin + "nexus-rdp-passwd", "--env"], code => {
            page.rdpSaving = false;
            page.rdpMessage = code === 0 ? Translation.tr("Remote desktop password saved.") : Translation.tr("The password couldn't be saved.");
            if (code === 0 && rdpPw.text === pw) rdpPw.text = "";
            page.refreshRdp();
        }, { "NX_RDP_PASS": pw });
    }
    function refreshRdp() {
        runner.run(["bash", "-c", "test -x \"$1nexus-rdpd\" && echo yes || echo no; systemctl --user is-active nexus-rdp; \"$1nexus-rdp-passwd\" --status && echo yes || echo no", "x", page.rdpBin], (c, out) => {
            const l = out.split("\n");
            page.rdpInstalled = l[0].trim() === "yes";
            page.rdpActive = l[1].trim() === "active";
            page.rdpHasPassword = (l[2] ?? "").trim() === "yes";
        });
    }
    Component.onCompleted: { refresh(); refreshKeep(); refreshRdp(); }

    SettingsGroup {
        SettingsRow {
            title: Translation.tr("Device name")
            subtitle: Translation.tr("How this computer appears to other devices. Needs your password.")
            SettingsTextField {
                id: nameField
                property string asked: ""
                implicitWidth: 220
                text: page.hostname
                validator: RegularExpressionValidator { regularExpression: /^([A-Za-z0-9][A-Za-z0-9-]{0,62})?$/ } // empty counts, or leaving the empty field does nothing
                onEditingFinished: {
                    if (nameField.asked) return; // Enter and then leaving the field: one question for the password
                    if (text === page.hostname || text.length === 0) { nameField.text = Qt.binding(() => page.hostname); return; }
                    nameField.asked = text;
                    runner.run(["hostnamectl", "set-hostname", text], code => {
                        nameField.asked = "";
                        if (code !== 0) nameField.text = Qt.binding(() => page.hostname); // else it asks again when the field is left
                        page.nameMessage = code === 0 ? "" : Translation.tr("The device name couldn't be changed.");
                        page.refresh();
                    });
                }
            }
        }
        SettingsRow {
            visible: page.nameMessage.length > 0
            title: page.nameMessage
            minHeight: 44
        }
    }

    SettingsGroup {
        title: Translation.tr("Remote login (SSH)")
        SettingsSwitchRow {
            title: Translation.tr("Remote login")
            subtitle: !page.sshInstalled ? Translation.tr("OpenSSH isn't installed.")
                : page.sshActive ? Translation.tr("Others can log in with: %1").arg(`ssh ${Quickshell.env("USER")}@${page.ip || page.hostname}`) : Translation.tr("Off")
            enabled: page.sshInstalled
            checked: page.sshActive
            onToggled: v => {
                if (v) runner.run(["systemctl", "enable", "--now", page.sshUnit], code => {
                    page.message = code === 0 ? "" : Translation.tr("Remote login couldn't be turned on.");
                    page.refresh();
                });
                else confirmOff.open();
            }
        }
        SettingsSwitchRow {
            title: Translation.tr("Keep terminals running")
            visible: page.keepInstalled
            subtitle: !page.keepAvailable ? Translation.tr("tmux isn't installed.")
                : Translation.tr("If the connection drops, your next login continues where you left off. Commands and file copies over SSH are not affected.")
            enabled: page.keepAvailable
            checked: page.keepOn
            onToggled: v => runner.run([page.rdpBin + "nexus-keep", v ? "--on" : "--off"], code => {
                page.message = code === 0 ? "" : Translation.tr("This setting couldn't be changed.");
                page.refreshKeep();
            })
        }
        SettingsRow {
            visible: page.keepInstalled && page.keepAvailable && !page.keepOn && page.sshActive
            title: Translation.tr("Keep a single terminal running")
            subtitle: Translation.tr("Run this on the other computer. Run it again to come back.") + "\n" + page.keepCommand
            SettingsButton {
                label: copiedKeep.running ? Translation.tr("Copied") : Translation.tr("Copy command")
                onClicked: { Quickshell.clipboardText = page.keepCommand; copiedKeep.restart(); }
                Timer { id: copiedKeep; interval: 2000 }
            }
        }
        SettingsRow {
            visible: page.message.length > 0
            title: page.message
            minHeight: 44
        }
    }

    SettingsGroup {
        title: Translation.tr("Remote desktop (RDP)")
        SettingsSwitchRow {
            title: Translation.tr("Remote desktop")
            subtitle: !page.rdpInstalled ? Translation.tr("The remote desktop server isn't installed.")
                : !page.rdpHasPassword ? Translation.tr("Set a remote desktop password first.")
                : page.rdpActive ? Translation.tr("Connect with a remote desktop app to %1 as %2. Works with the lid closed.").arg(page.ip || page.hostname).arg(Quickshell.env("USER"))
                : Translation.tr("Off")
            enabled: page.rdpInstalled && (page.rdpHasPassword || page.rdpActive)
            checked: page.rdpActive
            // turning it off asks first, like Remote login (it ends a remote desktop session in progress)
            onToggled: v => {
                if (v) page.setRdp(true);
                else confirmRdpOff.open();
            }
        }
        SettingsRow {
            title: Translation.tr("Remote desktop password")
            subtitle: page.rdpHasPassword ? Translation.tr("Set. Use a different password from your login password. A new one needs at least 8 characters.")
                                          : Translation.tr("Used by remote desktop apps to sign in (at least 8 characters).")
            SettingsTextField {
                id: rdpPw
                password: true
                placeholderText: page.rdpHasPassword ? Translation.tr("Change password") : Translation.tr("New password")
                onAccepted: page.saveRdpPassword()
            }
            SettingsButton {
                label: Translation.tr("Save")
                enabled: rdpPw.text.length > 0
                onClicked: page.saveRdpPassword()
            }
        }
        CfgText {
            visible: page.rdpInstalled
            title: Translation.tr("Tunnel address for remote desktop")
            subtitle: Translation.tr("The Cloudflare host name that leads to this computer's port 3389. Leave it empty if you have none.")
            path: "sharing.rdpTunnelHostname"
            placeholder: "rdp.example.com"
        }
        SettingsRow {
            title: Translation.tr("Connect from outside your network")
            subtitle: Translation.tr("Run this on the other computer, then connect its remote desktop app to localhost:13389. It needs cloudflared.") + "\n" + page.tunnelCommand
            visible: page.rdpInstalled && page.tunnelHost.length > 0
            SettingsButton {
                id: copyTunnel
                label: copiedTimer.running ? Translation.tr("Copied") : Translation.tr("Copy command")
                onClicked: { Quickshell.clipboardText = page.tunnelCommand; copiedTimer.restart(); }
                Timer { id: copiedTimer; interval: 2000 }
            }
        }
        SettingsRow {
            visible: page.rdpMessage.length > 0
            title: page.rdpMessage
            minHeight: 44
        }
    }

    // LocalSend runs only while its window is open: no start at login, no service
    SettingsGroup {
        title: Translation.tr("Nearby devices")
        visible: page.sendInstalled
        SettingsRow {
            title: Translation.tr("Send and receive files with LocalSend")
            subtitle: Translation.tr("For phones and computers on the same network that have LocalSend. This laptop can be found and can receive only while the LocalSend window is open. In Files, right-click a file and choose Send to a nearby device.")
            SettingsButton {
                label: Translation.tr("Open")
                onClicked: Act.launch(["localsend"], Translation.tr("Couldn't open LocalSend"))
            }
        }
    }


    SettingsDialog {
        id: confirmRdpOff
        title: Translation.tr("Turn off remote desktop?")
        description: Translation.tr("A remote desktop session in progress ends at once, and nobody can connect until you turn it back on here.")
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: confirmRdpOff.close() },
            SettingsButton {
                label: Translation.tr("Turn off")
                destructive: true
                onClicked: {
                    page.setRdp(false);
                    confirmRdpOff.close();
                }
            }
        ]
    }

    SettingsDialog {
        id: confirmOff
        title: Translation.tr("Turn off remote login?")
        description: Translation.tr("Nobody can log in over SSH until you turn it back on here. Connections that are open now stay open until they are closed.")
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: confirmOff.close() },
            SettingsButton {
                label: Translation.tr("Turn off")
                destructive: true // nobody gets in any more, so red like GNOME's destructive actions
                onClicked: {
                    runner.run(["systemctl", "disable", "--now"].concat(page.sshSocket ? [`${page.sshUnit}.socket`] : [], [page.sshUnit]), code => {
                        page.message = code === 0 ? "" : Translation.tr("Remote login couldn't be turned off.");
                        page.refresh();
                    });
                    confirmOff.close();
                }
            }
        ]
    }
}
