import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Date & time")

    property bool ntp: true
    property string timezone: ""
    property var zones: []
    property string message: ""

    Runner { id: runner }
    function refresh() {
        runner.run(["bash", "-c", "timedatectl show -p NTP -p Timezone; echo ---; timedatectl list-timezones"], (c, out) => {
            const [head, list] = out.split("---\n");
            const kv = {};
            for (const line of head.trim().split("\n")) {
                const i = line.indexOf("=");
                kv[line.slice(0, i)] = line.slice(i + 1);
            }
            page.ntp = kv.NTP === "yes";
            page.timezone = kv.Timezone ?? "";
            page.zones = (list ?? "").trim().split("\n").filter(Boolean);
        });
    }
    Component.onCompleted: refresh()
    function pickZone(zone) {
        runner.act(["timedatectl", "set-timezone", zone], code => {
            page.message = code !== 0 ? Translation.tr("Couldn't change the time zone.") : "";
            page.refresh();
        });
    }

    SettingsGroup {
        SettingsSwitchRow {
            title: Translation.tr("Automatic date and time")
            subtitle: Translation.tr("Uses the internet to keep the clock right. Changing this needs your password.")
            checked: page.ntp
            onToggled: v => runner.act(["timedatectl", "set-ntp", v ? "true" : "false"], code => {
                page.message = code !== 0 ? Translation.tr("Couldn't change automatic time.") : "";
                page.refresh();
            })
        }
        SettingsRow {
            title: Translation.tr("Time zone")
            subtitle: page.timezone.replace(/_/g, " ")
            clickable: true
            showChevron: true
            onClicked: tzDialog.open()
        }
        CfgSwitch {
            title: Translation.tr("Offer the local time when travelling")
            subtitle: Translation.tr("When you join a network, a service of Ubuntu or Fedora tells the place from your internet address. You are asked before the clock changes. Not through a VPN.")
            path: "time.offerLocal"
        }
        SettingsRow {
            visible: page.message.length > 0
            title: page.message
            minHeight: 44
        }
    }

    SettingsGroup {
        title: Translation.tr("Clock")
        SettingsRow {
            title: Translation.tr("Time format")
            SettingsSegmented {
                options: [{ label: Translation.tr("24-hour"), value: "hh:mm" }, { label: Translation.tr("AM / PM"), value: "h:mm AP" }]
                currentValue: Config.options.time.format === "h:mm ap" ? "h:mm AP" : Config.options.time.format
                onSelected: v => {
                    // keep the lock screen (hyprlock) in sync, as the shell always did
                    const conf = `${FileUtils.trimFileProtocol(Directories.config)}/hypr/hyprlock.conf`;
                    Quickshell.execDetached(["bash", "-c", v === "hh:mm" ? `sed -i 's/\\$TIME12\\b/$TIME/' '${conf}'` : `sed -i 's/\\$TIME\\b/$TIME12/' '${conf}'`]);
                    // GTK apps (file chooser "Modified" column, GNOME apps) follow the same 12 / 24 h choice
                    const cf = v === "hh:mm" ? "24h" : "12h";
                    Quickshell.execDetached(["bash", "-c", `gsettings set org.gnome.desktop.interface clock-format ${cf}; gsettings set org.gtk.Settings.FileChooser clock-format ${cf}; gsettings set org.gtk.gtk4.Settings.FileChooser clock-format ${cf}`]);
                    Config.options.time.format = v;
                }
            }
        }
        CfgSwitch {
            title: Translation.tr("Show seconds")
            subtitle: Translation.tr("In the bar and in the clocks on the desktop. The lock screen shows hours and minutes.")
            path: "time.secondPrecision"
        }
    }

    ChoiceDialog {
        id: tzDialog
        title: Translation.tr("Time zone")
        hint: Translation.tr("Search cities and regions")
        options: page.zones.map(z => ({ label: z.replace(/_/g, " ").replace(/\//g, " › "), value: z }))
        current: page.timezone
        onPicked: zone => page.pickZone(zone)
    }
}
