import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components
import qs.modules.common.act

// Recovery: older versions of files (~/.local/bin/nexus-versions) and the list of system snapshots with the exact
// steps to go back. This page only reads and explains: it never restores, deletes or starts anything by itself.
SettingsPage {
    id: page
    title: Translation.tr("Recovery")

    // ---- older versions of files
    property var home: null            // { on, count, last, first } from nexus-versions --last
    // ---- system snapshots
    property var states: []            // newest first: { n, ms, title, kind, old }
    property bool loading: true
    property string problem: ""
    property string diskId: ""
    property bool fastMenu: false      // nexus-esp-sync is installed: the start menu has a "NexusOS" entry with its own kernel copy
    property string kernel: "linux-zen"
    property bool all: false
    property var chosen: null
    property string way: "look"

    // For tests over IPC (`qs -c nexus ipc call settings pageCall recoveryState ""`)
    function recoveryState() {
        return { home: page.home, states: page.states.length, first: page.states[0] ?? null, problem: page.problem, disk: page.diskId.length > 0 };
    }
    function recoveryPreview(way) { // opens the steps of the newest state, or closes them ("")
        if (!way) { steps.close(); return; }
        page.way = way;
        page.explain(page.states[0]);
    }

    Runner { id: runner }
    Component.onCompleted: {
        runner.run([`${Quickshell.env("HOME")}/.local/bin/nexus-versions`, "--last"], (code, out) => {
            try { page.home = JSON.parse(out); } catch (e) { page.home = { on: false, count: 0, last: 0, first: 0 }; }
        });
        // second line: when today's start menu came to be; older states had another one
        runner.run(["bash", "-c", "findmnt -no UUID /; stat -c %Y /usr/local/bin/nexus-esp-sync 2>/dev/null || echo; cat \"/usr/lib/modules/$(uname -r)/pkgbase\" 2>/dev/null || echo; exec snapper -c root --jsonout list"], (code, out) => page.read(code, out));
    }

    function read(code, out) {
        page.loading = false;
        try {
            const at = out.indexOf("{");
            const [id, menu, kernel] = out.slice(0, at).split("\n").map(l => l.trim());
            const list = JSON.parse(out.slice(at)).root;
            page.diskId = id;
            page.fastMenu = Number(menu) > 0;
            if (kernel) page.kernel = kernel;
            const pre = {};
            list.forEach(s => { if (s.type === "pre") pre[s.number] = s.description; });
            page.states = list.filter(s => s.number > 0).map(s => {
                const ms = new Date(s.date.replace(" ", "T")).getTime();
                return { n: s.number, ms: ms, kind: page.kindOf(s), title: page.explainName(s, pre), old: ms < Number(menu) * 1000 };
            }).reverse();
        } catch (e) {
            page.problem = Translation.tr("The list of saved states can't be read.");
        }
    }
    function kindOf(s) {
        return s.type === "pre" || s.type === "post" ? "change" : s.cleanup === "timeline" ? "hourly" : "named";
    }
    // "pacman -S --noconfirm --needed loupe papers" -> "Before installing loupe, papers"
    function explainName(s, pre) {
        const cmd = s.type === "post" ? (pre[s["pre-number"]] ?? "") : s.description;
        const after = s.type === "post";
        if (s.type !== "pre" && s.type !== "post")
            return s.cleanup === "timeline" ? Translation.tr("Automatic hourly state") : s.description;
        const words = cmd.trim().split(/\s+/);
        const at = words.findIndex(w => /(^|\/)(pacman|yay|paru)$/.test(w));
        const args = at < 0 ? [] : words.slice(at + 1);
        const names = args.filter(w => !w.startsWith("-"))
            .map(w => w.includes("/") ? w.split("/").pop().replace(/-\d.*$/, "") : w).join(", ");
        const op = args.find(w => /^-[A-Z]/.test(w)) ?? args.find(w => /^--(sync|remove|upgrade)$/.test(w)) ?? "";
        if (/^-S.*u/.test(op)) return after ? Translation.tr("After a full update") : Translation.tr("Before a full update");
        if (names && /^(-R|--remove)/.test(op))
            return (after ? Translation.tr("After removing %1") : Translation.tr("Before removing %1")).arg(names);
        if (names && /^(-S|-U|--sync|--upgrade)/.test(op))
            return (after ? Translation.tr("After installing %1") : Translation.tr("Before installing %1")).arg(names);
        return after ? Translation.tr("After a change to the installed apps") : Translation.tr("Before a change to the installed apps");
    }

    function when(ms) {
        if (!ms) return Translation.tr("never");
        const d = new Date(ms), now = new Date(), y = new Date();
        y.setDate(y.getDate() - 1);
        const t = Qt.formatTime(d, Config.options?.time?.format ?? "hh:mm");
        if (d.toDateString() === now.toDateString()) return Translation.tr("Today, %1").arg(t);
        if (d.toDateString() === y.toDateString()) return Translation.tr("Yesterday, %1").arg(t);
        return `${Qt.formatDate(d, Config.options?.time?.dateFormat ?? "ddd, dd/MM")}, ${t}`;
    }

    property string stamp: ""
    function explain(s) {
        page.stamp = Qt.formatDateTime(new Date(), "yyyyMMdd-hhmmss");
        page.chosen = s;
        steps.open();
    }

    // Safe to paste twice: nothing is ever moved onto something that exists (-T), and a leftover copy stops the run.
    // Between the two moves there is no "@"; `comeBack` repairs that too. Tried by newfeat/layout-test.sh.
    readonly property string mountLine: `sudo mount -o subvolid=5 UUID=${page.diskId} /mnt &&`
    readonly property string commands: !page.chosen ? "" : [
        page.mountLine,
        `test ! -e /mnt/@new-${page.stamp} &&`,
        `sudo btrfs subvolume snapshot /mnt/@snapshots/${page.chosen.n}/snapshot /mnt/@new-${page.stamp} &&`,
        `sudo mv -T /mnt/@ /mnt/@before-${page.stamp} &&`,
        `sudo mv -T /mnt/@new-${page.stamp} /mnt/@ &&`,
        "echo Ready to restart; sudo umount /mnt"
    ].join("\n")
    readonly property string comeBack: [
        page.mountLine,
        "old=$(sudo ls /mnt | grep '^@before-' | tail -1 | grep .) &&",
        "{ test ! -e /mnt/@ || sudo mv -T /mnt/@ /mnt/@undone-$(date +%Y%m%d-%H%M%S); } &&",
        "sudo mv -T /mnt/$old /mnt/@ &&",
        "echo Ready to restart; sudo umount /mnt"
    ].join("\n")

    // ---------------------------------------------------------------- files
    SettingsGroup {
        title: Translation.tr("Previous versions of files")
        SettingsRow {
            title: Translation.tr("Last copy of your home folder")
            subtitle: !page.home ? Translation.tr("Looking…")
                : !page.home.on ? Translation.tr("Hourly copies are off.")
                : page.home.count === 1 ? page.when(page.home.last)
                : Translation.tr("%1 · %2 copies, the oldest: %3").arg(page.when(page.home.last)).arg(page.home.count).arg(page.when(page.home.first))
            SettingsButton {
                label: Translation.tr("Find a file…")
                enabled: !!page.home?.on
                onClicked: Act.launch([`${Quickshell.env("HOME")}/.local/bin/nexus-versions`], Translation.tr("Couldn't open the older copies"))
            }
        }
        SettingsRow {
            icon: "mouse"
            iconColor: Appearance.colors.colSubtext
            title: Translation.tr("Or start from Files")
            subtitle: Translation.tr("Right-click a file or folder and choose Previous versions. To find a deleted file, do it on the folder it was in.")
        }
        SettingsRow {
            icon: "hard_drive"
            iconColor: Appearance.colors.colSubtext
            title: Translation.tr("This is not a backup")
            subtitle: Translation.tr("The copies are on this laptop's own disk. They don't help if the disk breaks or the laptop is lost.")
        }
    }

    // ---------------------------------------------------------------- system
    SettingsGroup {
        title: Translation.tr("Go back to an earlier state")
        SettingsRow {
            title: Translation.tr("Saved states of the system")
            subtitle: page.loading ? Translation.tr("Looking…") : page.problem.length > 0 ? page.problem
                : Translation.tr("The system is saved every hour, and before and after every change to the installed apps. The buttons below only show the steps; nothing starts by itself. Your own files are not part of these states.")
        }
        Repeater {
            model: page.all ? page.states : page.states.slice(0, 8)
            delegate: SettingsRow {
                id: st
                required property var modelData
                title: st.modelData.title
                subtitle: `${page.when(st.modelData.ms)} · ${Translation.tr("number %1").arg(st.modelData.n)}`
                icon: st.modelData.kind === "change" ? "deployed_code" : st.modelData.kind === "hourly" ? "schedule" : "bookmark"
                iconColor: Appearance.colors.colSubtext
                SettingsButton {
                    label: Translation.tr("Show steps…")
                    onClicked: page.explain(st.modelData)
                }
            }
        }
        SettingsRow {
            visible: page.states.length > 8
            clickable: true
            title: page.all ? Translation.tr("Show fewer") : Translation.tr("Show all %1").arg(page.states.length)
            onClicked: page.all = !page.all
            MaterialSymbol {
                text: page.all ? "expand_less" : "expand_more"
                iconSize: 20
                color: Appearance.colors.colSubtext
            }
        }
    }

    component Step: RowLayout {
        id: step
        property string number: ""
        property string text: ""
        Layout.fillWidth: true
        spacing: Appearance.spacing.m
        StyledText {
            Layout.alignment: Qt.AlignTop
            Layout.preferredWidth: 14
            text: step.number
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.DemiBold
            color: Appearance.colors.colPrimary
        }
        StyledText {
            Layout.fillWidth: true
            text: step.text
            wrapMode: Text.Wrap
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer1
        }
    }

    component Lines: Rectangle {
        id: lines
        property string text: ""
        Layout.fillWidth: true
        implicitHeight: code.implicitHeight + 20
        radius: Appearance.rounding.verysmall
        color: Appearance.m3colors.m3surfaceContainerLow
        border.width: 1
        border.color: Qt.alpha(Appearance.colors.colOutlineVariant, 0.5)
        StyledText {
            id: code
            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 12 }
            text: lines.text
            textFormat: Text.PlainText
            wrapMode: Text.WrapAnywhere
            font.family: Appearance.font.family.monospace
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colOnLayer1
        }
    }
    component Note: StyledText {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        font.pixelSize: Appearance.font.pixelSize.smallie
        color: Appearance.colors.colSubtext
    }
    readonly property string menuChoice: page.fastMenu ? " " + Translation.tr("Choose “Arch Linux”, not “NexusOS”.") : ""
    readonly property string menuStep: Translation.tr("Restart. When the screen goes dark, press Esc once: a menu appears. If you see “grub>” instead, type “normal” and press Enter.")

    SettingsDialog {
        id: steps
        width: 620
        title: page.chosen?.title ?? ""
        description: page.chosen ? `${page.when(page.chosen.ms)} · ${Translation.tr("number %1").arg(page.chosen.n)}` : ""

        SettingsSegmented {
            options: [{ label: Translation.tr("Look first"), value: "look" }, { label: Translation.tr("Go back for good"), value: "back" }, { label: Translation.tr("Undo going back"), value: "undo" }]
            currentValue: page.way
            onSelected: v => page.way = v
        }
        StyledText {
            Layout.fillWidth: true
            visible: page.chosen?.old ?? false
            text: Translation.tr("This state is from before the present start menu was set up, so it may not start.")
            wrapMode: Text.Wrap
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.m3colors.m3error
        }
        ColumnLayout {
            Layout.fillWidth: true
            visible: page.way === "look"
            spacing: Appearance.spacing.s
            Step { number: "1"; text: page.menuStep }
            Step { number: "2"; text: Translation.tr("Choose “Arch Linux snapshots”, then the line with %1, then “vmlinuz-linux-zen”.").arg(`@snapshots/${page.chosen?.n ?? 0}/snapshot`).replace("linux-zen", page.kernel) }
            Step { number: "3"; text: Translation.tr("The system in this state can't be written to, so the start may stop before the desktop appears.") }
            Step { number: "4"; text: Translation.tr("Restart normally to return to the present system. It has not changed.") }
            Note { text: Translation.tr("Careful: your home folder is the present one there too, so changes to your own files are real. These steps have not been tried on this laptop yet.") }
        }
        ColumnLayout {
            Layout.fillWidth: true
            visible: page.way === "back"
            spacing: Appearance.spacing.s
            Step { number: "1"; text: Translation.tr("Connect the charger and save your work. Copy the lines under “Undo going back” into a file in your home folder: an older state may not have this page.") }
            Step { number: "2"; text: Translation.tr("Paste these lines into a terminal. The present system is kept under the name %1.").arg(`@before-${page.stamp}`) }
            Lines { text: page.commands }
            Step { number: "3"; text: Translation.tr("Don't restart unless it says “Ready to restart”. If it doesn't, paste the lines under “Undo going back” first.") }
            Step { number: "4"; text: page.menuStep + page.menuChoice }
            Step { visible: page.fastMenu; number: "5"; text: Translation.tr("When the desktop is back, run “sudo nexus-esp-sync” in a terminal. From then on it starts as usual.") }
            Note { text: Translation.tr("Apps, updates and system settings go back; your home folder doesn't. The lines were tried on a small copy of this disk layout, not on this laptop's own system.") }
        }
        ColumnLayout {
            Layout.fillWidth: true
            visible: page.way === "undo"
            spacing: Appearance.spacing.s
            Step { number: "1"; text: Translation.tr("Only after “Go back for good”: paste these lines into a terminal. They bring back the newest system that was kept. If the laptop doesn't start, they also work from an Arch USB stick.") }
            Lines { text: page.comeBack }
            Step { number: "2"; text: Translation.tr("When it says “Ready to restart”:") + " " + page.menuStep + page.menuChoice }
            Step { visible: page.fastMenu; number: "3"; text: Translation.tr("When the desktop is back, run “sudo nexus-esp-sync” in a terminal. From then on it starts as usual.") }
        }

        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton {
                visible: page.way !== "look"
                label: copied.running ? Translation.tr("Copied") : Translation.tr("Copy the lines")
                onClicked: { Quickshell.clipboardText = page.way === "undo" ? page.comeBack : page.commands; copied.restart(); }
                Timer { id: copied; interval: 2000 }
            },
            SettingsButton {
                label: Translation.tr("Close")
                suggested: true
                onClicked: steps.close()
            }
        ]
    }
}
