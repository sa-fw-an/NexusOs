import QtQuick
import Quickshell
import qs
import qs.services
import qs.services.core
import qs.services.dashboard
import qs.modules.common
import qs.modules.ii.bar

// The Dashboard on a screen with no horizontal bar to grow out of (the bar hidden or locked away, a vertical bar,
// or a screen left out of bar.screenList): top-centre of that screen. Otherwise it belongs to the bar clock
// (BarContent.qml).
Scope {
    LazyLoader {
        readonly property var onlyOn: Config.options.bar.screenList
        readonly property bool hasBar: GlobalStates.barOpen && !Config.options.bar.vertical
            && (onlyOn.length === 0 || onlyOn.includes(Dashboard.screenName))
        active: Dashboard.mapped && !hasBar
        component: DashboardPanel {
            screen: Screens.screens.find(s => s.name === Dashboard.screenName) ?? ActiveScreen.screen
            fromClock: false
            anchorRect: Qt.rect((screen?.width ?? 1920) / 2 - 80, 6, 160, 28)
        }
    }
}
