pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Bluetooth

/**
 * The one owner of the Bluetooth search. A list or page that wants results holds a BluetoothSearchUser; the search
 * runs while at least one of them is active, and "visible to others" while one of them asks for that.
 * Nothing else may set adapter.discovering: BlueZ reports a started search only later, and until then Quickshell drops
 * a stop (adapter.cpp, stopDiscovery). A list closed before the answer left the radio searching for good. Here the
 * wanted state is kept and compared again whenever BlueZ answers.
 */
Singleton {
    id: root
    property var adapter: Bluetooth.defaultAdapter
    property int limit: 5 * 60 * 1000 // a list left open must not keep the radio busy
    property var users: []            // [{ who, visible }]
    property bool expired: false
    readonly property bool powered: root.adapter?.enabled ?? false
    readonly property bool discovering: root.adapter?.discovering ?? false
    readonly property bool discoverable: root.adapter?.discoverable ?? false
    readonly property bool wanted: root.powered && !root.expired && root.users.length > 0
    readonly property bool wantedVisible: root.wanted && root.users.some(u => u.visible)
    property int tries: 0
    property int visibleTries: 0
    property bool asked: false // what BlueZ was asked for last

    PersistentProperties { // a reload ends the lists but not the search; it is ours to end
        id: kept
        reloadableId: "nexusBluetoothSearch"
        property bool started: false
        property bool madeVisible: false
        onLoaded: again.restart()
    }

    function load() {} // from shell.qml: the clean-up after a reload must not wait for the next list
    function join(who, visible) {
        const known = root.users.some(u => u.who === who);
        if (!known) root.expired = false; // a list opened now starts a new period
        root.users = root.users.filter(u => u.who !== who).concat([{ who, visible }]);
        if (!known) limiter.restart();
    }
    function leave(who) {
        if (root.users.some(u => u.who === who)) root.users = root.users.filter(u => u.who !== who);
    }

    // once per event-loop turn: a view that opens and closes in the same moment asks for nothing
    function later() { Qt.callLater(root.follow); }
    onWantedChanged: { root.tries = 0; root.later(); }
    onWantedVisibleChanged: { root.visibleTries = 0; root.later(); }
    onDiscoveringChanged: {
        if (root.discovering) root.tries = 0;
        else if (!root.wanted) kept.started = false; // ended; the next one may be somebody else's
        root.later();
    }
    onDiscoverableChanged: root.later() // this answer can come late as well
    onAdapterChanged: { root.tries = 0; root.later(); }

    function follow() {
        if (!root.adapter || settle.running) return;
        if (root.powered && root.wantedVisible !== root.discoverable && (root.wantedVisible || kept.madeVisible) && root.visibleTries < 6) {
            root.visibleTries++;
            settle.restart();
            kept.madeVisible = root.wantedVisible;
            root.adapter.discoverable = root.wantedVisible;
        }
        if (root.wanted === root.discovering) { again.stop(); return; }
        // Not known as ours: ask once all the same. It may be left over from before a reload, and BlueZ ends only the
        // caller's own search (adapter.c, stop_discovery); another program's goes on and we get an error.
        if (!root.wanted && !kept.started && root.tries > 0) return;
        if (again.running && root.asked === root.wanted) return; // on its way
        if (root.tries >= 6) return;               // BlueZ refuses: do not ask for ever
        root.tries++;
        if (root.wanted) kept.started = true;
        root.asked = root.wanted;
        again.restart(); // before asking: the answer can come at once
        settle.restart();
        root.adapter.discovering = root.wanted;
    }
    // BlueZ answers "Busy" to a start that comes right after a stop (a page left and opened again): one request, then a pause
    Timer { id: settle; interval: 1600; onTriggered: root.follow() }
    Timer { id: again; interval: 1500; onTriggered: root.follow() }
    Timer { id: limiter; interval: root.limit; onTriggered: root.expired = true }
}
