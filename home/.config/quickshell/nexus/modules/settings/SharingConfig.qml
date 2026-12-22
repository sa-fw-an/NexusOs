import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common.widgets
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Sharing")

    property string hostname: ""
    property bool sshActive: false
    property bool sshEnabled: false
    property bool sshInstalled: true
    property string ip: ""
    property string message: ""
    property string nameMessage: "" // was shown in the Secure Shell group
    // Remote desktop (nexus-rdp user service)
    readonly property string rdpBin: Quickshell.env("HOME") + "/.local/bin/"
    property bool rdpInstalled: false
    property bool rdpActive: false
    property bool rdpHasPassword: false
    property string rdpMessage: ""

    Runner { id: runner }
    function refresh() {
        runner.run(["bash", "-c", "hostnamectl --static; systemctl is-active sshd; systemctl is-enabled sshd; ip -4 -o addr show scope global | awk '{print $4}' | cut -d/ -f1 | head -1"], (c, out) => {
            const l = out.split("\n");
            page.hostname = l[0].trim();
            page.sshActive = l[1].trim() === "active";
            page.sshEnabled = l[2].trim() === "enabled";
            page.sshInstalled = !/not-found|No such/.test(l[2]);
            page.ip = (l[3] ?? "").trim();
        });
    }
    function setRdp(on) {
        runner.run(["systemctl", "--user", on ? "enable" : "disable", "--now", "nexus-rdp"], code => {
            page.rdpMessage = code === 0 ? "" : (on ? Translation.tr("Remote desktop couldn't be turned on.") : Translation.tr("Remote desktop couldn't be turned off."));
            page.refreshRdp();
        });
    }
    function saveRdpPassword() {
        const pw = rdpPw.text;
        if (pw.length < 4) { page.rdpMessage = Translation.tr("The password needs at least 4 characters."); return; }
        runner.run([page.rdpBin + "nexus-rdp-passwd", "--env"], code => {
            page.rdpMessage = code === 0 ? Translation.tr("Remote desktop password saved.") : Translation.tr("The password couldn't be saved.");
            page.refreshRdp();
        }, { "NX_RDP_PASS": pw });
        rdpPw.text = "";
    }
    function refreshRdp() {
        runner.run(["bash", "-c", "test -x \"$1nexus-rdpd\" && echo yes || echo no; systemctl --user is-active nexus-rdp; \"$1nexus-rdp-passwd\" --status && echo yes || echo no", "x", page.rdpBin], (c, out) => {
            const l = out.split("\n");
            page.rdpInstalled = l[0].trim() === "yes";
            page.rdpActive = l[1].trim() === "active";
            page.rdpHasPassword = (l[2] ?? "").trim() === "yes";
        });
    }
    Component.onCompleted: { refresh(); refreshRdp(); }

    SettingsGroup {
        SettingsRow {
            title: Translation.tr("Device name")
            subtitle: Translation.tr("How this computer appears to other devices. Needs your password.")
            SettingsTextField {
                implicitWidth: 220
                text: page.hostname
                validator: RegularExpressionValidator { regularExpression: /^[A-Za-z0-9][A-Za-z0-9-]{0,62}$/ }
                onEditingFinished: {
                    if (text === page.hostname || text.length === 0) return;
                    runner.run(["hostnamectl", "set-hostname", text], code => {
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
                if (v) runner.run(["systemctl", "enable", "--now", "sshd"], code => {
                    page.message = code === 0 ? "" : Translation.tr("Remote login couldn't be turned on.");
                    page.refresh();
                });
                else confirmOff.open();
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
            subtitle: page.rdpHasPassword ? Translation.tr("Set. Use your login password here too, or pick another; update it when you change your login password.")
                                          : Translation.tr("Used by remote desktop apps to sign in (at least 4 characters).")
            SettingsTextField {
                id: rdpPw
                password: true
                placeholderText: page.rdpHasPassword ? Translation.tr("Change password") : Translation.tr("New password")
                onAccepted: page.saveRdpPassword()
            }
            SettingsButton { // Enter was the only way to save it (mouse first)
                label: Translation.tr("Save")
                enabled: rdpPw.text.length > 0
                onClicked: page.saveRdpPassword()
            }
        }
        SettingsRow {
            visible: page.rdpMessage.length > 0
            title: page.rdpMessage
            minHeight: 44
        }
    }

    // removed the dead "Media sharing: not available" row (no DLNA server ships with NexusOS)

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
        description: Translation.tr("Anyone connected over SSH, including remote helpers, will be disconnected and can't log in again until you turn it back on here.")
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: confirmOff.close() },
            SettingsButton {
                label: Translation.tr("Turn off")
                destructive: true // cuts off SSH sessions, so red like GNOME's destructive actions
                onClicked: {
                    runner.run(["systemctl", "disable", "--now", "sshd"], () => page.refresh());
                    confirmOff.close();
                }
            }
        ]
    }
}
