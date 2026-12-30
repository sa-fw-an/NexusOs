pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.act
import qs.modules.settings.components

// Printers: around ~/.local/bin/nexus-printer (CUPS). Nothing runs until somebody opens this page or prints.
SettingsPage {
    id: page
    title: Translation.tr("Printers")

    readonly property string helper: Quickshell.env("HOME") + "/.local/bin/nexus-printer"
    property bool loaded: false
    property var state: ({ installed: true, ready: true, printers: [], jobs: [] })
    property string cost: ""
    property string busy: ""        // what is being done now, "" = nothing
    property string message: ""
    property bool unread: false     // the message is about the reading, and goes with the next one that works
    property var found: []
    property bool searched: false
    property bool searchFailed: false
    property bool asking: false     // the list of printers is being read
    property bool searching: false

    Runner { id: runner }

    function refresh() {
        page.asking = true;
        runner.run([page.helper, "status"], (code, out) => {
            page.asking = false;
            try {
                const state = JSON.parse(out);
                if (JSON.stringify(state) !== JSON.stringify(page.state)) page.state = state; // new rows only for something new: they lose the keyboard
                if (!page.loaded || page.unread) page.message = "";
                page.unread = false;
                page.loaded = true;
            } catch (e) {
                page.message = Translation.tr("The printers could not be read.");
                page.unread = true;
            }
            if (page.loaded && !page.state.installed && !page.cost) page.askCost();
        });
    }
    function askCost() {
        runner.run([page.helper, "size"], (code, out) => {
            const [d, i] = out.trim().split(" ").map(Number);
            page.cost = code === 0 && i > 0 ? Translation.tr("Downloads %1 MB, takes %2 MB on the disk. It only runs while something is printed.").arg(Math.max(1, Math.round(d / 1e6))).arg(Math.max(1, Math.round(i / 1e6))) : "";
        });
    }
    // `what` is shown while it runs; a password that was not given is not an error
    function run(what, args, done) {
        if (page.busy) return;
        page.busy = what;
        page.message = "";
        page.unread = false;
        runner.act([page.helper].concat(args), (code, out, err) => {
            page.busy = "";
            if (code !== 0 && code !== 126) page.message = args[0] === "install" ? page.installError(out + err) : (out.trim().split("\n")[0] || Translation.tr("That didn't work."));
            if (code === 0 && done) done();
            page.refresh();
        });
    }
    function installError(text) {
        return /resolve|unreachable|connect/i.test(text) ? Translation.tr("There is no internet connection. Nothing was installed.")
            : /404|target not found|unable to locate/i.test(text) ? Translation.tr("The program list of this computer is too old. Install the updates first, then try again.")
            : /unable to lock|could not get lock/i.test(text) ? Translation.tr("The computer is installing something else. Try again when it is finished.")
            : Translation.tr("Printing could not be installed.");
    }
    function search() {
        if (page.searching) return;
        page.searching = true;
        runner.run([page.helper, "find"], (code, out) => {
            page.searching = false;
            page.searched = true;
            let answer = { ok: false, found: [] };
            try { answer = JSON.parse(out); } catch (e) {}
            page.found = answer.found;
            page.searchFailed = !answer.ok && page.found.length === 0;
        });
    }
    Component.onCompleted: page.refresh()

    Timer { // only while the page is open: jobs move on by themselves
        interval: 4000
        repeat: true
        running: page.onScreen && page.loaded && page.state.installed && !page.busy && page.state.jobs.length > 0
        onTriggered: page.refresh()
    }

    SettingsGroup {
        visible: page.message.length > 0 || page.busy.length > 0
        SettingsRow {
            icon: page.busy ? "hourglass_top" : "error"
            iconColor: page.busy ? Appearance.colors.colPrimary : Appearance.colors.colError
            title: page.busy || page.message
            wrapTitle: true
            SettingsButton {
                visible: !page.loaded && !page.busy
                enabled: !page.asking
                label: page.asking ? Translation.tr("Checking…") : Translation.tr("Try again")
                onClicked: page.refresh()
            }
        }
    }
    SettingsGroup {
        visible: !page.loaded && page.message.length === 0
        SettingsRow { title: Translation.tr("Checking…") }
    }

    SettingsGroup {
        visible: page.loaded && !page.state.installed
        SettingsRow {
            icon: "print"
            title: Translation.tr("Printing is not installed yet")
            subtitle: page.cost
            SettingsButton {
                label: Translation.tr("Install printing")
                suggested: true
                enabled: !page.busy
                onClicked: page.run(Translation.tr("Installing. This can take a few minutes…"), ["install"], () => page.search())
            }
        }
    }

    SettingsGroup {
        visible: page.loaded && page.state.installed && !page.state.ready
        SettingsRow {
            icon: "print_disabled"
            title: Translation.tr("The print service does not answer")
            SettingsButton { label: Translation.tr("Try again"); onClicked: page.refresh() }
        }
    }

    SettingsGroup {
        title: Translation.tr("Your printers")
        visible: page.loaded && page.state.ready
        SettingsRow {
            visible: page.state.printers.length === 0
            title: Translation.tr("No printer added yet")
            subtitle: Translation.tr("Most printers in your network work without a driver. Search for them below.")
        }
        Repeater {
            model: page.state.printers
            delegate: SettingsRow {
                id: pr
                required property var modelData
                // CUPS only learns the state of a printer while it prints: with nothing waiting it is the state of last time
                readonly property bool now: pr.modelData.busy || pr.modelData.stopped || page.state.jobs.some(j => j.printer === pr.modelData.name)
                icon: pr.now && pr.modelData.problems.length || pr.modelData.stopped ? "print_error" : "print"
                iconColor: pr.now && pr.modelData.problems.length || pr.modelData.stopped ? Appearance.colors.colError : Appearance.colors.colOnLayer1
                title: pr.modelData.label
                subtitle: [pr.modelData.problems.length ? (pr.now ? "%1" : Translation.tr("Last time: %1")).replace("%1", () => pr.modelData.problems.map(w => Translation.tr(w)).join(" · ")) : pr.modelData.stopped ? Translation.tr("Stopped") : pr.modelData.busy ? Translation.tr("Printing…") : Translation.tr("Ready"),
                    pr.modelData.default && page.state.printers.length > 1 ? Translation.tr("used by default") : "", pr.modelData.place].filter(t => t).join(" · ")
                SettingsButton {
                    visible: pr.modelData.stopped
                    label: Translation.tr("Start again")
                    enabled: !page.busy
                    onClicked: page.run(Translation.tr("Starting the printer…"), ["resume", pr.modelData.name])
                }
                SettingsButton {
                    visible: !pr.modelData.default && page.state.printers.length > 1
                    label: Translation.tr("Use by default")
                    enabled: !page.busy
                    onClicked: page.run(Translation.tr("Saving…"), ["default", pr.modelData.name])
                }
                SettingsButton {
                    label: Translation.tr("Test page")
                    enabled: !page.busy && !pr.modelData.stopped
                    onClicked: page.run(Translation.tr("Sending the test page…"), ["test", pr.modelData.name])
                }
                SettingsButton {
                    label: Translation.tr("Remove")
                    enabled: !page.busy
                    onClicked: page.run(Translation.tr("Removing the printer…"), ["remove", pr.modelData.name])
                }
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Waiting to print")
        visible: page.state.jobs.length > 0
        Repeater {
            model: page.state.jobs
            delegate: SettingsRow {
                id: job
                required property var modelData
                title: Translation.tr("%1, job %2").arg(page.state.printers.find(p => p.name === job.modelData.printer)?.label ?? job.modelData.printer).arg(job.modelData.id.split("-").pop())
                subtitle: job.modelData.mine ? job.modelData.when : `${job.modelData.user} · ${job.modelData.when}`
                SettingsButton {
                    visible: job.modelData.mine
                    label: Translation.tr("Cancel")
                    enabled: !page.busy
                    onClicked: page.run(Translation.tr("Cancelling…"), ["cancel", job.modelData.id])
                }
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Add a printer")
        visible: page.loaded && page.state.ready
        headerSuffix: SettingsButton {
            label: page.searching ? Translation.tr("Searching…") : Translation.tr("Search")
            suggested: page.state.printers.length === 0
            enabled: !page.searching && !page.busy
            onClicked: page.search()
        }
        SettingsRow {
            visible: page.searched && !page.searching && page.found.length === 0
            title: page.searchFailed ? Translation.tr("That didn't work.") : Translation.tr("No new printer found")
            subtitle: Translation.tr("Switch the printer on and connect it to the same network, or plug in its USB cable. Older printers may need the address below.")
        }
        Repeater {
            model: page.found
            delegate: SettingsRow {
                id: fd
                required property var modelData
                icon: "print"
                title: fd.modelData.name
                subtitle: [fd.modelData.model !== fd.modelData.name ? fd.modelData.model : "", fd.modelData.place].filter(t => t).join(" · ")
                SettingsButton {
                    label: Translation.tr("Add")
                    suggested: true
                    enabled: !page.busy
                    onClicked: page.run(Translation.tr("Adding the printer…"), ["add", fd.modelData.name, fd.modelData.uri], () => page.found = page.found.filter(f => f.uri !== fd.modelData.uri))
                }
            }
        }
        SettingsRow {
            title: Translation.tr("By address")
            subtitle: Translation.tr("The name or number the printer has in the network, for example 192.0.2.20")
            SettingsTextField {
                id: address
                implicitWidth: 200
                wrapMode: TextEdit.NoWrap
                onAccepted: if (addByAddress.enabled) addByAddress.clicked()
            }
            SettingsButton {
                id: addByAddress
                label: Translation.tr("Add")
                enabled: !page.busy && address.text.trim().length > 0
                onClicked: page.run(Translation.tr("Adding the printer…"), ["add", address.text.trim(), address.text.trim()], () => address.text = "")
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Scan")
        SettingsRow {
            icon: "scanner"
            title: Translation.tr("Scan paper")
            subtitle: Translation.tr("Most scanners and printers with a scanner in your network work without a driver.")
            SettingsButton { // opens the program, or offers to install it
                label: Translation.tr("Open")
                onClicked: Act.launch([Quickshell.env("HOME") + "/.local/bin/nexus-open", "start", "scan"], Translation.tr("Couldn't open the scanner program"))
            }
        }
    }
}
