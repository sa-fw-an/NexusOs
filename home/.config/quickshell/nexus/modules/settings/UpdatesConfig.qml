import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.settings.components

// Updates: status and a button around ~/.local/bin/nexus-update. Checking uses `nexus-pkg updates` (checkupdates on
// Arch, a private copy of the apt lists on Ubuntu; no root); updating always opens a terminal where nexus-update asks for sudo itself. Nothing runs on its own.
SettingsPage {
    id: page
    title: Translation.tr("Updates")

    readonly property string stateFile: `${FileUtils.trimFileProtocol(Directories.state)}/user/settings-updates.json`
    property bool aur: false
    property real lastCheck: 0          // ms since epoch, 0 = never
    property var pending: []            // ["pkg old -> new", ...]
    property var pendingAur: []
    property bool checking: false
    property string checkError: ""
    property string backend: "arch"     // nexus-pkg backend: "arch" | "ubuntu"
    property string lastUpgrade: ""     // from the package manager's log
    property bool rebootNeeded: false   // running kernel's modules are gone (kernel upgraded)
    property bool reloginNeeded: false  // running Hyprland differs from the installed one
    property string kernelInfo: ""
    property string hyprInfo: ""

    // For tests over IPC (`qs -c nexus ipc call settings pageCall updatesState ""`)
    function updatesState() {
        return { lastCheck: page.lastCheck, pending: page.pending.length, pendingAur: page.pendingAur.length, aur: page.aur,
                 checking: page.checking, error: page.checkError, rebootNeeded: page.rebootNeeded,
                 reloginNeeded: page.reloginNeeded, lastUpgrade: page.lastUpgrade };
    }

    Runner { id: runner }

    FileView {
        id: state
        path: page.stateFile
        printErrors: false
        onLoaded: {
            try {
                const j = JSON.parse(state.text());
                page.aur = !!j.aur;
                page.lastCheck = j.lastCheck ?? 0;
                page.pending = j.pending ?? [];
                page.pendingAur = j.pendingAur ?? [];
            } catch (e) {}
            // only check by itself when the last check is over an hour old (checking never installs anything)
            // or no longer agrees with the bar's count
            if (Date.now() - page.lastCheck > 3600000 || page.pending.length !== Updates.count) page.check();
        }
        onLoadFailed: page.check()
    }
    function save() {
        state.setText(JSON.stringify({ aur: page.aur, lastCheck: page.lastCheck, pending: page.pending, pendingAur: page.pendingAur }, null, 2));
    }

    function readStatus() {
        runner.run(["bash", "-c", [
            'P="$HOME/.local/bin/nexus-pkg"; echo "backend=$("$P" backend)"',
            '"$P" reboot-needed && echo "reboot=1" || echo "reboot=0"; echo "kernel=$(uname -r)"',
            'run=$(hyprctl version -j 2>/dev/null | jq -r ".version // .tag // empty" | sed "s/^v//")',
            'inst=$("$P" version hyprland | sed "s/-[0-9]*$//")',
            'echo "hypr=$run|$inst"',
            'echo "last=$("$P" last-upgrade)"'].join("; ")],
            (code, out) => {
                const v = {};
                out.trim().split("\n").forEach(l => { const i = l.indexOf("="); if (i > 0) v[l.slice(0, i)] = l.slice(i + 1); });
                page.backend = v.backend || "arch";
                page.rebootNeeded = v.reboot === "1";
                page.kernelInfo = v.kernel ?? "";
                const [run, inst] = (v.hypr ?? "|").split("|");
                page.reloginNeeded = !!run && !!inst && !inst.startsWith(run) && !run.startsWith(inst);
                page.hyprInfo = run && inst ? Translation.tr("running %1, installed %2").arg(run).arg(inst) : "";
                const d = v.last ? new Date(v.last) : null; // 2026-12-09T23:26 (local time)
                page.lastUpgrade = d && !isNaN(d.getTime()) ? page.when(d.getTime()) : "";
            });
    }

    function check() {
        if (page.checking) return;
        page.checking = true;
        page.checkError = "";
        runner.run(["bash", "-c", 'P="$HOME/.local/bin/nexus-pkg"; "$P" updates; rc=$?; echo "@@rc=$rc"; if [ "$1" = 1 ]; then echo "@@aur"; "$P" updates-aur; fi; exit 0', "x", page.aur ? "1" : "0"],
            (code, out) => {
                const lines = out.split("\n");
                const rcLine = lines.find(l => l.startsWith("@@rc=")) ?? "@@rc=1";
                const rc = Number(rcLine.slice(5));
                const aurAt = lines.indexOf("@@aur");
                const repo = lines.slice(0, lines.indexOf(rcLine)).filter(l => l.trim().length > 0);
                const aurList = aurAt >= 0 ? lines.slice(aurAt + 1).filter(l => l.trim().length > 0) : [];
                page.checking = false;
                if (rc !== 0 && rc !== 2) { // nexus-pkg updates: 0 = updates, 2 = none, 1 = error (offline, db lock)
                    page.checkError = rc === 127 ? Translation.tr("The package pacman-contrib is needed to check for updates.")
                        : Translation.tr("Couldn't check for updates. Are you online?");
                    return;
                }
                page.pending = repo;
                Updates.setCount(repo.length); // the bar, the notice and this page agree
                page.pendingAur = aurList;
                page.lastCheck = Date.now();
                page.save();
                page.readStatus();
            });
    }

    function updateNow() {
        const cmd = `nexus-update${page.aur ? " --aur" : ""}; echo; read -rp "Done. Press Enter to close. "`;
        Quickshell.execDetached(["kitty", "--title", "NexusOS update", "-e", "bash", "-lc", cmd]);
    }

    Component.onCompleted: page.readStatus()

    readonly property int total: page.pending.length + (page.aur ? page.pendingAur.length : 0)
    function when(ms) {
        if (!ms) return Translation.tr("never");
        const d = new Date(ms);
        const t = Qt.formatTime(d, Config.options?.time?.format ?? "hh:mm");
        const y = new Date(); y.setDate(y.getDate() - 1);
        if (d.toDateString() === y.toDateString()) return Translation.tr("yesterday %1").arg(t);
        const sameDay = d.toDateString() === new Date().toDateString();
        return sameDay ? Translation.tr("today %1").arg(t)
            : Qt.formatDateTime(d, `${Config.options?.time?.dateFormat ?? "ddd, dd/MM"} ${Config.options?.time?.format ?? "hh:mm"}`);
    }

    // ---------------------------------------------------------------- status
    SettingsGroup {
        SettingsRow {
            minHeight: 92
            MaterialShapeWrappedMaterialSymbol {
                id: statusIcon
                shape: MaterialShape.Shape.Cookie9Sided
                text: page.checking ? "sync" : page.total > 0 ? "system_update" : "check"
                iconSize: 24
                padding: Appearance.spacing.m
                color: page.total > 0 ? Appearance.colors.colPrimaryContainer : Appearance.colors.colSecondaryContainer
                colSymbol: page.total > 0 ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnSecondaryContainer
                RotationAnimation on rotation {
                    running: page.checking
                    loops: Animation.Infinite
                    from: 0; to: 360
                    duration: 2400  // motion-lint: ignore (indeterminate progress: M3 keeps loading indicators)
                    onRunningChanged: if (!running) statusIcon.rotation = 0
                }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.xxs
                StyledText {
                    Layout.fillWidth: true
                    text: page.checking ? Translation.tr("Checking for updates…")
                        : page.checkError ? page.checkError
                        : page.total === 0 ? Translation.tr("Your system is up to date")
                        : page.total === 1 ? Translation.tr("1 update available") : Translation.tr("%1 updates available").arg(page.total)
                    font.pixelSize: Appearance.font.pixelSize.normal
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnLayer1
                }
                StyledText {
                    Layout.fillWidth: true
                    // wrap only between the two parts (no orphaned "PM" on its own line)
                    text: Translation.tr("Last checked %1").arg(page.when(page.lastCheck)).replace(/ /g, "\u00a0") + (page.lastUpgrade ? " · " + Translation.tr("last updated %1").arg(page.lastUpgrade).replace(/ /g, "\u00a0") : "")
                    wrapMode: Text.Wrap
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colSubtext
                }
            }
            SettingsButton {
                label: page.checking ? Translation.tr("Checking…") : Translation.tr("Check now")
                suggested: page.total === 0
                enabled: !page.checking
                onClicked: page.check()
            }
            SettingsButton {
                label: Translation.tr("Update now")
                suggested: page.total > 0 // tonal when there's nothing to install
                // hidden while checking or when the check found nothing (GNOME Software / macOS show it only with updates)
                visible: page.total > 0 && !page.checking
                onClicked: page.updateNow()
            }
        }
        SettingsRow {
            title: page.rebootNeeded ? Translation.tr("Restart needed") : page.reloginNeeded ? Translation.tr("Log out and back in") : Translation.tr("No restart needed")
            subtitle: page.rebootNeeded ? Translation.tr("A new kernel is installed; the running one (%1) is from before the update.").arg(page.kernelInfo)
                : page.reloginNeeded ? Translation.tr("Hyprland was updated (%1). Log out and in so it and its plugins load.").arg(page.hyprInfo)
                : Translation.tr("Everything that's running is up to date.")
            MaterialSymbol {
                text: page.rebootNeeded || page.reloginNeeded ? "restart_alt" : "check_circle"
                iconSize: 22
                color: page.rebootNeeded || page.reloginNeeded ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
            }
        }
    }

    // ---------------------------------------------------------------- pending list
    SettingsGroup {
        title: Translation.tr("Waiting to install")
        visible: page.total > 0
        SettingsRow {
            belowContent: ColumnLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.xs
                Repeater {
                    model: page.pending.concat(page.aur ? page.pendingAur.map(l => `${l}  (AUR)`) : []).slice(0, 14)
                    delegate: RowLayout {
                        id: pkg
                        required property string modelData
                        readonly property var parts: modelData.split(/\s+/)
                        Layout.fillWidth: true
                        spacing: Appearance.spacing.m
                        StyledText {
                            Layout.preferredWidth: 220
                            text: pkg.parts[0]
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.smallie
                            color: Appearance.colors.colOnLayer1
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: pkg.parts.slice(1).join(" ").replace("->", "→")
                            elide: Text.ElideRight
                            font.family: Appearance.font.family.monospace
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
                StyledText {
                    visible: page.total > 14
                    text: Translation.tr("and %1 more").arg(page.total - 14)
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }

    // ---------------------------------------------------------------- options
    SettingsGroup {
        title: Translation.tr("Options")
        // the background check (services/Updates.qml, the top bar's update badge) had no switch
        // (GNOME Software "Automatic updates" / macOS "Check for updates")
        CfgSwitch {
            title: Translation.tr("Check for updates automatically")
            subtitle: Translation.tr("The top bar shows how many updates are waiting. Nothing is installed without you.")
            path: "updates.enableCheck"
        }
        CfgCombo {
            visible: Config.options.updates.enableCheck
            title: Translation.tr("Check every")
            path: "updates.checkInterval"
            comboWidth: 180
            options: {
                const o = [{ label: Translation.tr("Hour"), value: 60 }, { label: Translation.tr("2 hours"), value: 120 },
                    { label: Translation.tr("6 hours"), value: 360 }, { label: Translation.tr("12 hours"), value: 720 },
                    { label: Translation.tr("Day"), value: 1440 }];
                const cur = Config.options.updates.checkInterval;
                return o.some(e => e.value === cur) ? o : o.concat([{ label: Translation.tr("%1 minutes").arg(cur), value: cur }]);
            }
        }
        SettingsSwitchRow {
            visible: page.backend === "arch"
            title: Translation.tr("Include AUR packages")
            subtitle: Translation.tr("Also updates packages built from the AUR (yay). Slower, and they may need a confirmation.")
            checked: page.aur
            onToggled: v => {
                page.aur = v;
                page.save();
                if (v) page.check();
            }
        }
        SettingsRow {
            icon: "extension" // info icon in the leading slot (a trailing icon reads as a button)
            iconColor: Appearance.colors.colSubtext
            title: Translation.tr("Hyprland plugins rebuild themselves")
            subtitle: Translation.tr("After a Hyprland update, nexus-update rebuilds the title bar and window snapping plugins for the new version.")
        }
        SettingsRow {
            icon: "back_hand"
            iconColor: Appearance.colors.colSubtext
            title: Translation.tr("Updates never run on their own")
            subtitle: Translation.tr("Checking only looks. Installing happens in a terminal when you press Update now.")
        }
    }
}
