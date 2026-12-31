pragma ComponentBehavior: Bound
import qs.services
import qs.services.core
import qs.services.dashboard
import qs.services.server
import qs.modules.common
import qs.modules.common.act
import qs.modules.common.functions
import qs.modules.common.motion
import qs.modules.common.themeicons
import qs.modules.common.widgets
import qs.modules.ii.bar.dashboard.rows
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// System: how busy and warm the computer is, whether it can be reached from outside and by whom, the user's own services
// (dashboard.services) and the programs that use the most. Nothing is read while the page is not on screen.
Item {
    id: root
    readonly property bool live: root.visible && Dashboard.open && HyprlandData.screensOn
    ServiceRef { service: ServerState; active: root.visible }
    ServiceRef { service: ResourceUsage; active: root.visible }
    onLiveChanged: if (root.live) root.start()
    Component.onCompleted: if (root.live) root.start()
    function start() {
        Qt.callLater(ServerState.refreshUnits); // it does nothing before the reference above is held
        root.look();
    }
    function look() {
        if (!topProc.running) topProc.running = true;
        if (!ownProc.running && root.units.length > 0) ownProc.running = true;
    }
    Timer { running: root.live; interval: 5000; repeat: true; onTriggered: root.look() }

    property var programs: []
    Process {
        id: topProc
        command: ["bash", Quickshell.shellPath("scripts/server/top.sh"), "12"]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = text.split("\n").map(l => l.split("\t")).filter(p => p.length === 3).map(p => ({ name: p[0], memory: Number(p[1]), cpu: Number(p[2]) }));
                if (found.length > 0) root.programs = found;
            }
        }
    }
    readonly property var units: Array.from(new Set(Config.options.dashboard.services)).filter(u => u)
    onUnitsChanged: if (root.live) root.look()
    property var own: [] // { unit, state, about }
    Process {
        id: ownProc
        command: ["bash", Quickshell.shellPath("scripts/server/services.sh")].concat(root.units)
        stdout: StdioCollector { onStreamFinished: root.own = text.split("\n").map(l => l.split("\t")).filter(p => p.length === 3).map(p => ({ unit: p[0], state: p[1], about: p[2] })) }
    }
    function size(kib) { return kib >= 1048576 ? `${(kib / 1048576).toFixed(1)} GB` : `${Math.round(kib / 1024)} MB`; }
    function appName(name) { return ({ qs: Translation.tr("NexusOS desktop"), Hyprland: Translation.tr("Windows (Hyprland)") })[name] ?? name; }
    function word(state) {
        return state === "active" ? Translation.tr("On") : state === "activating" || state === "reloading" ? Translation.tr("Starting…") : state === "failed" ? Translation.tr("Failed")
            : state === "missing" ? Translation.tr("Not installed") : state === "unknown" ? "…" : Translation.tr("Off");
    }
    function people(n) { return n === 1 ? Translation.tr("1 connection") : Translation.tr("%1 connections").arg(n); }

    ColumnLayout {
        anchors.fill: parent
        spacing: Appearance.spacing.m

        DashCard { // now
            Layout.fillWidth: true
            Layout.preferredHeight: Appearance.room(132)
            title: Translation.tr("Now")
            RowLayout {
                anchors.fill: parent
                spacing: Appearance.spacing.l
                Repeater {
                    model: ["cpu", "ram", "disk", "heat", "up"]
                    ColumnLayout {
                        id: fact
                        required property string modelData
                        readonly property real share: modelData === "cpu" ? ResourceUsage.cpuUsage : modelData === "ram" ? ResourceUsage.memoryUsedPercentage
                            : modelData === "disk" ? (ServerState.diskTotal > 0 ? ServerState.diskUsed / ServerState.diskTotal : 0) : modelData === "heat" ? Math.min(1, ServerState.cpuTemp / 100) : -1
                        readonly property bool known: modelData === "cpu" ? ResourceUsage.cpuReady : modelData === "ram" ? ResourceUsage.ready : modelData === "disk" ? ServerState.diskTotal > 0
                            : modelData === "heat" ? ServerState.cpuTemp > 0 : ServerState.ready
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        spacing: Appearance.spacing.xxs
                        StyledText {
                            Layout.fillWidth: true
                            fontSizeMode: Text.HorizontalFit
                            elide: Text.ElideRight
                            minimumPixelSize: Appearance.font.pixelSize.normal
                            text: !fact.known ? "--" : fact.modelData === "heat" ? `${Math.round(ServerState.cpuTemp)}°` : fact.modelData === "up" ? DateTime.formatDuration(ServerState.uptime, false) : `${Math.round(fact.share * 100)}%`
                            color: Appearance.colors.colOnSurface
                            font.family: Appearance.font.family.expressive
                            font.weight: Font.Bold
                            font.pixelSize: Appearance.font.pixelSize.huge
                            font.letterSpacing: Appearance.font.digitSpacing(Appearance.font.pixelSize.huge)
                        }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: ({ cpu: Translation.tr("Processor"), ram: Translation.tr("Memory"), disk: Translation.tr("Disk"), heat: Translation.tr("Heat"), up: Translation.tr("Running for") })[fact.modelData]
                            color: Appearance.colors.colOnSurfaceVariant
                            font.pixelSize: Appearance.font.pixelSize.smaller
                        }
                        Rectangle { // as the gauges of the Overview
                            Layout.fillWidth: true
                            Layout.topMargin: Appearance.spacing.xs
                            implicitHeight: 6
                            radius: Math.min(3, Appearance.rounding.full)
                            color: Appearance.colors.colTrack
                            opacity: fact.share >= 0 ? 1 : 0
                            Rectangle {
                                anchors.left: parent.left // fills from the right in a turned window
                                height: parent.height
                                radius: parent.radius
                                width: fact.known && fact.share > 0 ? Math.max(height, Math.round(parent.width * Math.min(1, fact.share))) : 0
                                color: fact.share > 0.9 ? Appearance.colors.colError : Appearance.colors.colPrimary
                                Behavior on width { enabled: root.visible; Anim { type: Anim.StandardLarge } }
                            }
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Appearance.spacing.m

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                spacing: Appearance.spacing.m
                DashCard { // reached from outside
                    readonly property var parts: [
                        { name: "SSH", icon: "terminal", state: ServerState.sshd, more: ServerState.sshClients > 0 ? root.people(ServerState.sshClients) : "" },
                        { name: Translation.tr("Tunnel"), icon: "cloud", state: ServerState.cloudflared, more: "" },
                        { name: Translation.tr("Remote Desktop"), icon: "connected_tv", state: ServerState.rdp, more: ServerState.rdpClients > 0 ? root.people(ServerState.rdpClients) : "" }
                    ].filter(p => p.state !== "off").concat(root.own.filter(o => root.units.includes(o.unit)).map(o => ({ name: o.about.replace(/ +\(.*\)$/, ""), icon: "deployed_code", state: o.state, more: "", unit: o.unit })))
                    id: services
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    title: Translation.tr("Services")
                    pad: 8
                    titleX: 16
                    EmptyHint {
                        x: 8
                        width: parent.width - 16
                        visible: services.parts.length === 0
                        text: Translation.tr("This computer can't be reached from outside. Settings › Sharing turns that on.")
                    }
                    RowList {
                        model: ScriptModel { values: services.parts.map(p => p.unit ?? p.name) } // keys: with new objects ScriptModel gives rows each other's service
                        delegate: TabRow {
                            id: part
                            required property string modelData
                            readonly property var fact: services.parts.find(p => (p.unit ?? p.name) === part.modelData) ?? ({ name: "", icon: "", state: "unknown", more: "" })
                            readonly property bool down: part.fact.state === "failed" || part.fact.state === "inactive"
                            width: ListView.view.width
                            opens: false
                            icon: part.fact.icon
                            title: part.fact.name
                            titleElide: Text.ElideRight
                            detail: part.fact.more
                            trailing: root.word(part.fact.state)
                            alarm: part.fact.state === "failed"
                            actionIcon: part.fact.unit && part.down ? "play_arrow" : ""
                            actionTip: Translation.tr("Start")
                            onActed: { Act.run(["systemctl", "--user", "start", "--", part.fact.unit], Translation.tr("Couldn't start %1").arg(part.fact.name)); again.restart(); }
                        }
                    }
                    Timer { id: again; interval: 1500; onTriggered: root.look() }
                }
                DashCard {
                    visible: ServerState.events.length > 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: contentTop + pad + Math.min(3, ServerState.events.length) * (Appearance.room(48) + 4) - 4
                    title: Translation.tr("Last logins")
                    pad: 8
                    titleX: 16
                    RowList {
                        model: ServerState.events
                        delegate: TabRow {
                            required property var modelData
                            width: ListView.view.width
                            opens: false
                            icon: modelData.kind === "ssh" ? "terminal" : "connected_tv"
                            title: modelData.text
                            detail: modelData.count > 1 ? Translation.tr("%1 times").arg(modelData.count) : ""
                            trailing: NotificationUtils.getFriendlyNotifTimeString(modelData.t * 1000)
                        }
                    }
                }
            }

            DashCard {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                title: Translation.tr("Uses the most memory")
                pad: 8
                titleX: 16
                RowList {
                    model: ScriptModel { values: root.programs.map(p => p.name) }
                    delegate: TabRow {
                        id: prog
                        required property string modelData
                        readonly property var fact: root.programs.find(p => p.name === prog.modelData) ?? ({ memory: 0, cpu: 0 })
                        width: ListView.view.width
                        icon: "memory"
                        image: { const e = DesktopEntries.heuristicLookup(prog.modelData); return e?.icon ? ThemeIcons.path(e.icon, true) : ""; }
                        title: root.appName(prog.modelData)
                        titleElide: Text.ElideRight
                        detail: prog.fact.cpu >= 1 ? Translation.tr("%1% of the processor").arg(Math.round(prog.fact.cpu)) : ""
                        trailing: root.size(prog.fact.memory)
                        onOpened: { Dashboard.hide(); Act.shell(Config.options.apps.taskManager, Translation.tr("Couldn't open the task manager")); }
                    }
                }
            }
        }
    }
}
