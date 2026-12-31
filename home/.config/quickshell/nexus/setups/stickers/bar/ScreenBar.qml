// From impasto (github.com/andreumassanet/impasto), bar/Bar.qml. GPL-3.0.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.services
import qs.services.core
import qs.services.dashboard
import qs.services.island
import qs.services.media
import qs.services.perfcount
import qs.modules.common
import qs.modules.ii.bar
import "../theme"

// One screen's bar: the capsules in a thin window that takes its place, the island in a window of its own above
// them, so growing never resizes a surface.
Scope {
    id: root

    required property ShellScreen screen
    readonly property string name: root.screen?.name ?? ""
    readonly property bool here: ActiveScreen.name === root.name
    readonly property bool autoHide: Config.options.bar.autoHide.enable
    readonly property bool shown: !root.autoHide || barHover.hovered || island.busy || tray.busy || root.superShow
    property bool superShow: false

    Component.onDestruction: { // the timers that would say it go with this bar
        if (MediaIsland.screenName === root.name) { MediaIsland.hide(); MediaIsland.closed() }
        if (root.here) DynamicIsland.closed()
    }

    // the page the island is opened to, "" when it is closed
    property string page: ""

    function open(name: string): void {
        if (name === "media") return MediaIsland.show(root.name)
        if (MediaIsland.open) MediaIsland.hide()
        Dashboard.hide()
        root.page = name
    }
    function close(): void {
        if (root.page === "media") MediaIsland.hide()
        root.page = ""
    }
    function toggle(name: string): void { if (root.page === name) root.close(); else root.open(name) }

    // the music page is the same card the rest of the shell opens through MediaIsland
    readonly property bool mediaWanted: MediaIsland.open && MediaIsland.screenName === root.name
    onMediaWantedChanged: {
        if (root.mediaWanted) root.page = "media"
        else if (root.page === "media") root.page = ""
    }
    Timer {
        running: MediaIsland.mapped && !MediaIsland.open && MediaIsland.screenName === root.name
        interval: 200
        onTriggered: MediaIsland.closed()
    }
    Timer {
        running: DynamicIsland.mapped && !DynamicIsland.current && root.here
        interval: 200
        onTriggered: DynamicIsland.closed()
    }

    Connections {
        target: Dashboard
        function onOpenChanged() { if (Dashboard.open) root.close() }
    }
    Connections {
        target: GlobalStates
        enabled: root.autoHide && Config.options.bar.autoHide.showWhenPressingSuper.enable
        function onSuperDownChanged() {
            if (GlobalStates.superDown) superLater.restart()
            else { superLater.stop(); root.superShow = false }
        }
    }
    Timer { id: superLater; interval: Config.options.bar.autoHide.showWhenPressingSuper.delay; onTriggered: root.superShow = true }

    PanelWindow {
        id: bar
        screen: root.screen
        color: "transparent"
        anchors { top: true; left: true; right: true }
        implicitHeight: Theme.barTop + Theme.capsuleHeight + 10
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: root.autoHide && !(root.shown && Config.options.bar.autoHide.pushWindows) ? 0 : Appearance.sizes.baseBarHeight
        WlrLayershell.namespace: "nexus-setup:bar"
        mask: Region {
            Region { item: left }
            Region { item: right }
            Region { item: edge }
        }
        ScreenTap {}
        Component.onCompleted: GlobalFocusGrab.addPersistent(bar)
        Component.onDestruction: GlobalFocusGrab.removePersistent(bar)

        HoverHandler { id: barHover } // of the window: what moves off the screen with the bar feels no pointer
        Item { // what is left to reach for while the bar is hidden
            id: edge
            width: parent.width
            height: root.autoHide ? (root.shown ? parent.height : 2) : 0
        }

        Item {
            anchors.fill: parent
            transform: Translate { y: root.shown ? 0 : -bar.height; Behavior on y { NumberAnimation { duration: Theme.durationMedium; easing.type: Theme.easing } } }
            opacity: 0
            Component.onCompleted: opacity = 1
            Behavior on opacity { NumberAnimation { duration: Theme.durationMedium } }

            Row {
                id: left
                x: Math.round(parent.width / 2 - island.restWidth / 2 - Theme.radiusNotch * 2 - width)
                y: Theme.barTop
                spacing: Theme.capsuleSpacing
                Behavior on x { NumberAnimation { duration: Theme.durationMorph; easing.type: Theme.easing } }

                Desks { id: desks; screen: root.screen }

                Capsule {
                    id: overview
                    pad: 0
                    Chip {
                        glyph: "󰕰"
                        tip: Tr.t("Overview")
                        onClicked: Hyprland.dispatch('hl.dsp.event("mc:toggle")')
                    }
                }

                Capsule {
                    id: search
                    Chip {
                        glyph: "󰍉"
                        tip: Tr.t("Search")
                        onClicked: Hyprland.dispatch('hl.dsp.global("spotlight:apps")')
                    }
                    Chip {
                        glyph: "󰕮"
                        tip: Tr.t("Dashboard")
                        open: Dashboard.open && Dashboard.screenName === root.name
                        onClicked: Dashboard.toggle(root.name)
                    }
                }
            }

            Row {
                id: right
                readonly property int place: Math.round(parent.width / 2 + island.restWidth / 2 + Theme.radiusNotch * 2)
                x: place
                y: Theme.barTop
                spacing: Theme.capsuleSpacing
                Behavior on x { NumberAnimation { duration: Theme.durationMorph; easing.type: Theme.easing } }

                Status { id: status; bar: root }
                Gauges { id: gauges; bar: root }
                Signs { id: signs }
                Tray {
                    id: tray
                    // many programs on a small screen: beside the search, where there is room
                    readonly property real rightNeed: right.place + status.width + gauges.width + (signs.visible ? signs.width + right.spacing : 0) + 2 * right.spacing + width
                    readonly property real leftNeed: desks.width + overview.width + search.width + 3 * left.spacing + width
                    parent: rightNeed > bar.width && leftNeed <= bar.width - right.place ? left : right
                }
            }
        }
    }

    Island {
        id: island
        bar: root
        barWindow: bar
    }

    LazyLoader {
        id: board
        readonly property bool here: !Setups.has("dashboard") && Dashboard.screenName === root.name
        readonly property bool wantedNow: board.here && Dashboard.mapped
        activeAsync: board.here && Dashboard.built
        onWantedNowChanged: if (board.wantedNow) board.active = true
        Component.onDestruction: if (board.loading) board.item; // as BarContent.qml
        component: DashboardPanel {
            screen: root.screen
            anchorRect: Qt.rect((root.screen.width - island.restWidth) / 2, 0, island.restWidth, Theme.capsuleHeight + 2 * Theme.barTop)
        }
    }
}
