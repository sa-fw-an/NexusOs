pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common

/**
 * Offers the local time after a journey (Settings > Date & time, off until it is turned on). Looks once each time a network with
 * internet is joined; nexus-timezone finds the zone and remembers what it has offered.
 */
Singleton {
    id: root

    property bool keeper: false // only the shell asks, not Settings when it runs as a program of its own
    readonly property bool wanted: root.keeper && Config.ready && Config.options.time.offerLocal
    readonly property string network: !root.wanted || Network.noInternet ? "" : Network.wifiLinked ? `wifi ${Network.wifiName}` : Network.ethernet ? "cable" : ""
    property var offer: ({})

    function load() { root.keeper = true; }
    onNetworkChanged: if (root.network !== "") settle.restart(); else settle.stop()

    Timer { id: settle; interval: 15000; onTriggered: look.running = true } // the route and the first check of the internet need a moment
    Process {
        id: look
        command: [`${Quickshell.env("HOME")}/.local/bin/nexus-timezone`, "look", Config.options.time.format.toLowerCase().includes("ap") ? "12" : "24"]
        stdout: StdioCollector {
            onStreamFinished: {
                const [before, zone, here, there] = this.text.trim().split("\n");
                if (!there) return;
                root.offer = { before: before, zone: zone, here: here, there: there };
                if (ask.running) ask.signal(2); // an older question goes first: its answer would be taken for this one
                else ask.running = true;
            }
        }
    }
    readonly property string city: (root.offer.zone ?? "").split("/").pop().replace(/_/g, " ")
    Process {
        id: ask
        // INT: notify-send closes its notification, then exits
        command: ["timeout", "-s", "INT", "3600", "notify-send", "-a", Translation.tr("Date & time"), "-i", "preferences-system-time", "-A", `set=${Translation.tr("Change it")}`, "-A", `keep=${Translation.tr("Keep")}`, "--",
            Translation.tr("Change the clock to %1 time?").arg(root.city), Translation.tr("It would show %1 instead of %2.").arg(root.offer.there).arg(root.offer.here)]
        property var asked: null
        onStarted: ask.asked = root.offer
        stdout: StdioCollector {
            onStreamFinished: if (this.text.trim() === "set" && ask.asked === root.offer) change.running = true
        }
        onExited: if (ask.asked !== root.offer) Qt.callLater(() => ask.running = true)
    }
    Process {
        id: change
        command: [`${Quickshell.env("HOME")}/.local/bin/nexus-timezone`, "set", root.offer.zone ?? "", root.offer.before ?? ""]
        onExited: code => { if (code !== 0) Quickshell.execDetached(["notify-send", "-a", Translation.tr("Date & time"), "--", Translation.tr("Couldn't change the time zone.")]); }
    }
}
