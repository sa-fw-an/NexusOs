import QtQuick
import Quickshell
import qs.services
import qs.modules.settings.components

// Repairs of the package manager (~/.local/bin/nexus-repair), at the end of Settings > Updates. Each starts with a button and asks
// for the password; looking for damage changes nothing.
SettingsGroup {
    id: root
    title: Translation.tr("If updating or installing fails")
    visible: root.able !== null

    readonly property Runner runner: Runner {}
    readonly property string repair: `${Quickshell.env("HOME")}/.local/bin/nexus-repair`
    property var able: null            // { backend, stuck, keys, servers } from nexus-repair state
    property var broken: null          // { fix, update, other } from nexus-repair damaged
    property string busy: ""           // the repair that is running
    property string said: ""           // how the last one ended, shown in its row
    property string saidOf: ""
    function readRepair() {
        root.runner.run([root.repair, "state"], (code, out) => { try { root.able = JSON.parse(out); } catch (e) { root.able = null; } });
    }
    function mend(what, args, done) {
        if (root.busy) return;
        root.busy = what;
        root.saidOf = "";
        root.runner.act([root.repair, what].concat(args), (code, out, err) => {
            root.busy = "";
            root.saidOf = what;
            root.said = code === 0 ? done : code === 126 ? Translation.tr("Nothing was changed: the password was not given.")
                : code === 3 ? Translation.tr("Something is being installed right now. Try again when it is done.")
                : what === "servers" ? Translation.tr("Not enough servers answered. Your list stays as it was.")
                : what === "keys" ? Translation.tr("That didn't work. The keys from before are back.")
                : what === "reinstall" ? Translation.tr("That didn't work. Update the system, then try again.") : Translation.tr("That didn't work.");
            if (what === "reinstall" && code === 0) root.findDamage();
            root.readRepair();
        });
    }
    function findDamage() {
        if (root.busy) return;
        root.busy = "damaged";
        root.broken = null;
        root.runner.run([root.repair, "damaged"], (code, out) => {
            root.busy = "";
            try { root.broken = JSON.parse(out); } catch (e) { root.broken = null; root.saidOf = "reinstall"; root.said = Translation.tr("That didn't work."); }
        });
    }
    readonly property string damageText: {
        const b = root.broken;
        if (!b) return Translation.tr("Looks for missing or changed program files, for example after a power cut. This takes about a minute.");
        const t = [];
        if (b.fix.length) t.push(Translation.tr("Damaged: %1.").arg(b.fix.join(", ")));
        if (b.update.length) t.push(Translation.tr("Repaired by the next update: %1.").arg(b.update.join(", ")));
        if (b.other.length) t.push(Translation.tr("Not from the system's own sources, so install them again yourself: %1.").arg(b.other.join(", ")));
        return t.join(" ") || Translation.tr("No damage was found.");
    }
    Component.onCompleted: root.readRepair()

    SettingsRow {
        visible: root.able?.stuck || root.saidOf === "unlock"
        title: Translation.tr("An installation was cut off")
        subtitle: root.saidOf === "unlock" ? root.said : Translation.tr("Until this is repaired, nothing can be installed or updated.")
        SettingsButton {
            visible: root.able?.stuck ?? false
            enabled: !root.busy
            suggested: true
            label: root.busy === "unlock" ? Translation.tr("Repairing…") : Translation.tr("Repair")
            onClicked: root.mend("unlock", [], Translation.tr("Repaired. Installing and updating work again."))
        }
    }
    SettingsRow {
        title: Translation.tr("Damaged programs")
        subtitle: root.saidOf === "reinstall" && root.said ? root.said : root.damageText
        SettingsButton {
            enabled: !root.busy
            label: root.busy === "damaged" ? Translation.tr("Looking…") : Translation.tr("Look")
            onClicked: { root.saidOf = ""; root.findDamage(); }
        }
        SettingsButton {
            visible: root.broken?.fix.length > 0
            enabled: !root.busy
            suggested: true
            label: root.busy === "reinstall" ? Translation.tr("Repairing…") : Translation.tr("Repair")
            onClicked: root.mend("reinstall", root.broken.fix, "")
        }
    }
    SettingsRow {
        visible: root.able?.servers ?? false
        title: Translation.tr("Slow downloads")
        subtitle: root.saidOf === "servers" ? root.said : Translation.tr("Measures the download servers and uses the fastest. Your present list is kept beside the new one.")
        SettingsButton {
            enabled: !root.busy
            label: root.busy === "servers" ? Translation.tr("Measuring…") : Translation.tr("Find faster servers")
            onClicked: root.mend("servers", [], Translation.tr("The fastest servers are in use now."))
        }
    }
    SettingsRow {
        visible: root.able?.keys ?? false
        title: Translation.tr("“Signature is invalid” or “unknown trust”")
        subtitle: root.saidOf === "keys" ? root.said : Translation.tr("Makes the keys that check downloads anew. Keys that you added yourself have to be added again.")
        SettingsButton {
            enabled: !root.busy
            label: root.busy === "keys" ? Translation.tr("Repairing…") : Translation.tr("Renew the keys")
            onClicked: root.mend("keys", [], Translation.tr("The keys are new."))
        }
    }
}
