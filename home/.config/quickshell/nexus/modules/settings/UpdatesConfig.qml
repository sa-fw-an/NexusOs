import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.settings.components
import qs.modules.common.act
import qs.modules.common.store

// Updates: status and a button around ~/.local/bin/nexus-update. Checking uses `nexus-pkg updates` (checkupdates on
// Arch, a private copy of the apt lists on Ubuntu; no root). "Update now" runs nexus-update --gui: one password question in a
// window, and it goes on when Settings is closed. With AUR packages it opens a terminal, they ask questions. Nothing runs on its own.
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
    property string aurError: ""
    property string backend: "arch"     // nexus-pkg backend: "arch" | "ubuntu"
    property string lastUpgrade: ""     // from the package manager's log
    property bool rebootNeeded: false   // running kernel's modules are gone (kernel upgraded)
    property bool reloginNeeded: false  // running Hyprland differs from the installed one
    property var oldServices: []        // still run the version from before the upgrade
    property var news: []               // what Arch announced since the last upgrade
    property bool newsMissing: false
    property var leftovers: []          // settings files that an update left beside ours (nexus-repair)
    property string kernelInfo: ""
    property string hyprInfo: ""

    // For tests over IPC (`qs -c nexus ipc call settings pageCall updatesState ""`)
    function updatesState() {
        return { lastCheck: page.lastCheck, pending: page.pending.length, pendingAur: page.pendingAur.length, aur: page.aur,
                 checking: page.checking, error: page.checkError, rebootNeeded: page.rebootNeeded,
                 reloginNeeded: page.reloginNeeded, lastUpgrade: page.lastUpgrade, news: page.news.length, newsMissing: page.newsMissing,
                 leftovers: page.leftovers.length, oldServices: page.oldServices };
    }
    readonly property string repair: `${FileUtils.trimFileProtocol(Directories.home)}/.local/bin/nexus-repair`

    Runner { id: runner }

    SafeFile {
        id: state
        label: "updates page"
        history: false // found again by the next check
        path: page.stateFile
        onLoaded: {
            try {
                const j = JSON.parse(state.text());
                page.aur = !!j.aur;
                page.lastCheck = j.lastCheck ?? 0;
                page.pending = j.pending ?? [];
                page.pendingAur = j.pendingAur ?? [];
                page.news = j.news ?? [];
            } catch (e) {}
            // only check by itself when the last check is over an hour old (checking never installs anything)
            // or no longer agrees with the bar's count
            if (Math.abs(Date.now() - page.lastCheck) > 3600000 || page.pending.length !== Updates.count) page.check();
        }
        onLoadFailed: page.check()
    }
    function save() {
        state.setText(JSON.stringify({ aur: page.aur, lastCheck: page.lastCheck, pending: page.pending, pendingAur: page.pendingAur, news: page.news }, null, 2));
    }

    function readStatus() {
        runner.run(["bash", "-c", [
            'P="$HOME/.local/bin/nexus-pkg"; echo "backend=$("$P" backend)"',
            '"$P" reboot-needed && echo "reboot=1" || echo "reboot=0"; echo "kernel=$(uname -r)"',
            'run=$(hyprctl version -j 2>/dev/null | jq -r ".version // .tag // empty" | sed "s/^v//")',
            'inst=$("$P" version hyprland | sed "s/-[0-9]*$//")',
            'echo "hypr=$run|$inst"',
            'echo "last=$("$P" last-upgrade)"',
            'echo "old=$("$P" old-services | tr "\\n" " ")"'].join("; ")],
            (code, out) => {
                const v = {};
                out.trim().split("\n").forEach(l => { const i = l.indexOf("="); if (i > 0) v[l.slice(0, i)] = l.slice(i + 1); });
                page.backend = v.backend || "arch";
                page.rebootNeeded = v.reboot === "1";
                page.oldServices = (v.old ?? "").split(" ").filter(x => x);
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
        page.aurError = "";
        page.readNews();
        page.readLeftovers();
        const withAur = page.aur;
        runner.run(["bash", "-c", 'P="$HOME/.local/bin/nexus-pkg"; "$P" updates; rc=$?; echo "@@rc=$rc"; if [ "$1" = 1 ]; then echo "@@aur"; "$P" updates-aur || [ $? = 2 ] || echo "@@aurbad"; fi; exit 0', "x", page.aur ? "1" : "0"],
            (code, out) => {
                const lines = out.split("\n");
                const rcLine = lines.find(l => l.startsWith("@@rc=")) ?? "@@rc=1";
                const rc = Number(rcLine.slice(5));
                const aurAt = lines.indexOf("@@aur");
                const repo = lines.slice(0, lines.indexOf(rcLine)).filter(l => l.trim().length > 0);
                const aurList = aurAt >= 0 ? lines.slice(aurAt + 1).filter(l => l.trim().length > 0) : [];
                page.checking = false;
                if (page.aur && !withAur) { page.check(); return; } // switched on meanwhile
                if (rc !== 0 && rc !== 2) { // nexus-pkg updates: 0 = updates, 2 = none, 1 = error (offline, db lock)
                    page.checkError = rc === 127 ? Translation.tr("The package pacman-contrib is needed to check for updates.")
                        : Translation.tr("Couldn't check for updates. Are you online?");
                    return;
                }
                page.pending = repo;
                Updates.setCount(repo.length); // the bar, the notice and this page agree
                if (!aurList.includes("@@aurbad")) page.pendingAur = aurList;
                else page.aurError = Translation.tr("The AUR did not answer. Updates of its packages may be missing here."); // the last list stays
                page.lastCheck = Date.now();
                page.save();
                page.readStatus();
            });
    }

    function readNews() {
        runner.run([`${FileUtils.trimFileProtocol(Directories.home)}/.local/bin/nexus-pkg`, "news"], (code, out) => {
            page.newsMissing = code !== 0; // the ones from the last time stay
            if (code !== 0) return;
            try { page.news = out.trim() ? JSON.parse(out) : []; } catch (e) { page.newsMissing = true; return; }
            if (page.lastCheck > 0) page.save();
        });
    }
    function readLeftovers() {
        runner.run([page.repair, "leftovers"], (code, out) => {
            try { page.leftovers = JSON.parse(out); } catch (e) { page.leftovers = []; }
        });
    }
    function settle(how, file) {
        compare.working = true;
        runner.act([page.repair, how, file], (code, out, err) => {
            compare.working = false;
            page.readLeftovers();
            if (code === 126) return;
            if (code === 0) compare.close();
            else compare.problem = err.trim().split("\n").pop() || Translation.tr("That didn't work.");
        });
    }

    // updated in a terminal (with AUR packages also from here): the bar counts again by itself, this page follows
    Connections {
        target: Updates
        function onCountChanged() { if (page.lastCheck > 0 && !page.updating && Updates.count !== page.pending.length) page.check(); }
    }

    // what nexus-update --gui is doing: update.state holds one line
    readonly property string cacheDir: `${FileUtils.trimFileProtocol(Directories.home)}/.cache/nexus`
    property string updateState: ""     // "" | running | cancelled | failed | partial
    property string updateText: ""
    property int updatePid: 0
    readonly property bool updating: page.updateState === "running"
    onUpdateStateChanged: if (page.updateState === "failed") repairs.readRepair()
    FileView {
        id: progress
        path: `${page.cacheDir}/update.state`
        printErrors: false
        onLoaded: {
            const m = /^(running (\d+)|\w+) ?(.*)$/.exec(progress.text().trim());
            if (!m) return;
            const was = page.updateState;
            page.updateText = m[3];
            page.updatePid = parseInt(m[2] ?? "0");
            page.updateState = m[2] ? "running" : m[1];
            if (page.updating) // it may have ended without a word (the computer was switched off)
                runner.run(["kill", "-0", `${page.updatePid}`], code => { if (code !== 0) page.updateState = ""; });
            else if (was === "running" && (m[1] === "done" || m[1] === "partial")) page.check();
            else if (was === "") page.updateState = ""; // how an earlier one ended is no news
        }
    }
    Timer { interval: 1000; repeat: true; running: page.updating; onTriggered: progress.reload() }

    function updateNow() {
        if (!page.aur) {
            page.updateState = "running";
            page.updateText = Translation.tr("Asking for your password");
            // how the last one ended is still written there, and would be read as the end of this one
            Quickshell.execDetached(["bash", "-c", `grep -qs "^running" "$1/update.state" || rm -f "$1/update.state"; [ -x "$2" ] && exec "$2" --gui; mkdir -p "$1"; echo "failed $3" > "$1/update.state"`,
                "x", page.cacheDir, `${FileUtils.trimFileProtocol(Directories.home)}/.local/bin/nexus-update`, Translation.tr("The update program is missing.")]);
            return;
        }
        const cmd = `"$HOME/.local/bin/nexus-update" --aur; rc=$?; echo; [ $rc = 0 ] && m=Done. || m="The update did not finish: see above."; read -rp "$m Press Enter to close. "`;
        Act.launch(["kitty", "--title", "NexusOS update", "-e", "bash", "-lc", cmd], Translation.tr("Couldn't open the update window"));
    }

    Component.onCompleted: { page.readStatus(); page.readLeftovers(); }

    readonly property int total: page.pending.length + (page.aur ? page.pendingAur.length : 0)
    function when(ms) {
        if (!ms) return Translation.tr("never");
        const d = new Date(ms);
        const t = Qt.locale().toString(d, Config.options?.time?.format ?? "hh:mm");
        const y = new Date(); y.setDate(y.getDate() - 1);
        if (d.toDateString() === y.toDateString()) return Translation.tr("yesterday %1").arg(t);
        const sameDay = d.toDateString() === new Date().toDateString();
        return sameDay ? Translation.tr("today %1").arg(t)
            : Qt.locale().toString(d, `${Config.options?.time?.dateFormat ?? "ddd, dd/MM"} ${Config.options?.time?.format ?? "hh:mm"}`);
    }

    // ---------------------------------------------------------------- status
    SettingsGroup {
        SettingsRow {
            minHeight: 92
            MaterialShapeWrappedMaterialSymbol {
                id: statusIcon
                shape: MaterialShape.Shape.Cookie9Sided
                text: page.checking || page.updating ? "sync" : page.updateState === "failed" || page.checkError ? "priority_high" : page.total > 0 ? "system_update" : "check"
                iconSize: 24
                padding: Appearance.spacing.m
                color: page.total > 0 ? Appearance.colors.colPrimaryContainer : Appearance.colors.colSecondaryContainer
                colSymbol: page.total > 0 ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnSecondaryContainer
                RotationAnimation on rotation {
                    running: page.checking || page.updating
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
                    text: page.updating ? Translation.tr("Updating your system")
                        : page.checking ? Translation.tr("Checking for updates…")
                        : page.updateState === "failed" ? Translation.tr("The update did not finish")
                        : page.updateState === "partial" ? Translation.tr("The update is installed, but not everything was rebuilt")
                        : page.checkError ? page.checkError
                        : page.total === 0 && page.aurError ? page.aurError
                        : page.total === 0 ? Translation.tr("Your system is up to date")
                        : page.total === 1 ? Translation.tr("1 update available") : Translation.tr("%1 updates available").arg(page.total)
                    wrapMode: Text.Wrap // the reason why a check failed is a sentence
                    font.pixelSize: Appearance.font.pixelSize.normal
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnLayer1
                }
                StyledText {
                    Layout.fillWidth: true
                    // wrap only between the two parts (no orphaned "PM" on its own line)
                    text: page.updating ? page.updateText + ". " + Translation.tr("You can go on working. Do not switch the computer off.")
                        : page.updateState === "failed" || page.updateState === "partial" ? page.updateText
                        : page.updateState === "cancelled" ? Translation.tr("Nothing was changed: the password was not given.")
                        : (page.total > 0 && page.aurError ? page.aurError + " " : "") + Translation.tr("Last checked %1").arg(page.when(page.lastCheck)).replace(/ /g, "\u00a0") + (page.lastUpgrade ? " · " + Translation.tr("last updated %1").arg(page.lastUpgrade).replace(/ /g, "\u00a0") : "")
                    wrapMode: Text.Wrap
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colSubtext
                }
            }
            SettingsButton {
                label: page.checking ? Translation.tr("Checking…") : Translation.tr("Check now")
                suggested: page.total === 0
                enabled: !page.checking && !page.updating
                onClicked: page.check()
            }
            SettingsButton {
                visible: page.updateState === "failed" || page.updateState === "partial"
                label: Translation.tr("Show details")
                onClicked: Act.launch(["xdg-open", `${page.cacheDir}/update.log`], Translation.tr("Couldn't open the details"))
            }
            SettingsButton {
                label: page.updateState === "failed" ? Translation.tr("Try again") : Translation.tr("Update now")
                suggested: page.total > 0 // tonal when there's nothing to install
                // hidden while checking or when the check found nothing (GNOME Software / macOS show it only with updates)
                visible: page.total > 0 && !page.checking && !page.updating
                onClicked: page.updateNow()
            }
        }
        SettingsRow {
            readonly property bool services: !page.rebootNeeded && !page.reloginNeeded && page.oldServices.length > 0
            id: restartRow
            title: page.rebootNeeded ? Translation.tr("Restart needed") : restartRow.services ? Translation.tr("Restart when it suits you") : page.reloginNeeded ? Translation.tr("Log out and back in") : Translation.tr("No restart needed")
            subtitle: page.rebootNeeded ? Translation.tr("A new kernel is installed; the running one (%1) is from before the update.").arg(page.kernelInfo)
                : page.reloginNeeded ? Translation.tr("Hyprland was updated (%1). Log out and in so it and its plugins load.").arg(page.hyprInfo)
                : restartRow.services ? Translation.tr("These still run the version from before the update: %1.").arg(page.oldServices.join(", "))
                : Translation.tr("Everything that's running is up to date.")
            MaterialSymbol {
                text: page.rebootNeeded || page.reloginNeeded || restartRow.services ? "restart_alt" : "check_circle"
                iconSize: 22
                color: page.rebootNeeded || page.reloginNeeded ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
            }
        }
    }

    // ---------------------------------------------------------------- news
    SettingsGroup {
        title: Translation.tr("Read before updating")
        visible: page.total > 0 && (page.news.length > 0 || page.newsMissing)
        Repeater {
            model: page.news
            delegate: SettingsRow {
                id: item
                required property var modelData
                icon: "campaign"
                wrapTitle: true
                title: item.modelData.title
                subtitle: Qt.locale().toString(new Date(`${item.modelData.date}T12:00`), Config.options?.time?.dateFormat ?? "ddd, dd/MM")
                belowContent: StyledText {
                    Layout.fillWidth: true
                    Layout.leftMargin: Appearance.spacing.xl + Appearance.spacing.s // under the title, beside the icon
                    text: item.modelData.text
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colSubtext
                }
                SettingsButton {
                    visible: item.modelData.link.startsWith("https://archlinux.org/")
                    label: Translation.tr("Open")
                    onClicked: Act.launch(["xdg-open", item.modelData.link], Translation.tr("Couldn't open the page"))
                }
            }
        }
        SettingsRow {
            visible: page.newsMissing
            icon: "cloud_off"
            iconColor: Appearance.colors.colSubtext
            title: Translation.tr("The news of Arch Linux could not be loaded")
            subtitle: Translation.tr("Sometimes an update needs a step by hand, which is announced there.")
            SettingsButton {
                label: Translation.tr("Open")
                onClicked: Act.launch(["xdg-open", "https://archlinux.org/news/"], Translation.tr("Couldn't open the page"))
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

    // ---------------------------------------------------------------- settings files
    SettingsGroup {
        title: Translation.tr("Settings files left by updates")
        visible: page.leftovers.length > 0
        Repeater {
            model: page.leftovers
            delegate: SettingsRow {
                id: left
                required property var modelData
                wrapTitle: true
                icon: "description"
                iconColor: Appearance.colors.colSubtext
                title: left.modelData.mine
                subtitle: left.modelData.kind === "old" ? Translation.tr("From a program that was removed.") : Translation.tr("You changed this file, so the new one was put beside it.")
                SettingsButton {
                    label: Translation.tr("Compare…")
                    onClicked: compare.show(left.modelData)
                }
            }
        }
    }

    SettingsDialog {
        id: compare
        property var item: null
        property var rows: []
        property int more: 0
        property string problem: ""
        property bool working: false
        readonly property bool old: compare.item?.kind === "old"
        function show(item) {
            compare.item = item;
            compare.rows = [];
            compare.more = 0;
            compare.problem = "";
            compare.open();
            runner.run([page.repair, "diff", item.file], (code, out) => {
                if (compare.item?.file !== item.file) return;
                try {
                    const d = JSON.parse(out);
                    compare.rows = d.lines;
                    compare.more = d.more;
                    compare.problem = d.error === "secret" ? Translation.tr("Only the administrator can read this file, so the difference can't be shown.")
                        : d.error ? Translation.tr("This file can't be shown as text.")
                        : d.lines.length === 0 ? Translation.tr("Both files say the same.") : "";
                } catch (e) { compare.problem = Translation.tr("That didn't work."); }
            });
        }
        width: 680
        title: compare.item?.mine ?? ""
        description: compare.old ? Translation.tr("Its program is gone. You can put the file away.")
            : compare.item?.fixed ? Translation.tr("− is in your file, + is in the new one. This file was written for this computer, so yours should stay.")
            : Translation.tr("− is in your file, + is in the new one.")
        Rectangle {
            Layout.fillWidth: true
            visible: compare.rows.length > 0
            implicitHeight: Math.min(340, list.contentHeight + 16)
            radius: Appearance.rounding.verysmall
            color: Appearance.m3colors.m3surfaceContainerLow
            border.width: 1
            border.color: Qt.alpha(Appearance.colors.colOutlineVariant, 0.5)
            StyledListView {
                id: list
                anchors { fill: parent; margins: 8 }
                clip: true
                model: compare.rows
                delegate: StyledText {
                    required property var modelData
                    width: list.width
                    text: `${modelData[0] === "-" ? "−" : modelData[0]} ${modelData[1]}`
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAnywhere
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: modelData[0] === "+" ? Appearance.colors.colPrimary : modelData[0] === "-" ? Appearance.m3colors.m3error : Appearance.colors.colSubtext
                }
            }
        }
        StyledText {
            Layout.fillWidth: true
            visible: text.length > 0
            text: compare.problem || (compare.more > 0 ? Translation.tr("and %1 more").arg(compare.more) : "")
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colSubtext
        }
        StyledText {
            Layout.fillWidth: true
            text: Translation.tr("Whatever you choose, the other file is kept in /var/lib/nexusos/settings.")
            wrapMode: Text.Wrap
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colSubtext
        }
        buttons: [
            SettingsButton {
                label: Translation.tr("Cancel")
                onClicked: compare.close()
            },
            Item { Layout.fillWidth: true },
            SettingsButton {
                visible: !compare.old && !(compare.item?.fixed ?? true)
                enabled: !compare.working
                label: Translation.tr("Use the new one")
                onClicked: page.settle("use", compare.item.file)
            },
            SettingsButton {
                enabled: !compare.working
                suggested: true
                label: compare.old ? Translation.tr("Put away") : Translation.tr("Keep mine")
                onClicked: page.settle("keep", compare.item.file)
            }
        ]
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
            subtitle: Translation.tr("Also updates packages built from the AUR (yay). Slower, and they ask questions in a terminal.")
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
            subtitle: Translation.tr("Checking only looks. Installing starts only when you press Update now.")
        }
    }

    RepairGroup { id: repairs }
}
