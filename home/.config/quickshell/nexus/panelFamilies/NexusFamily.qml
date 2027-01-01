import QtQuick
import QtQml
import Quickshell
import qs

import qs.modules.common
import qs.modules.ii.apps
import qs.services
import qs.modules.ii.background
import qs.modules.ii.bar
import qs.modules.ii.bar.standalone
import qs.modules.ii.barTips
import qs.modules.ii.captureBar
import qs.modules.ii.cheatsheet
import qs.modules.ii.displayMode
import qs.modules.ii.dock
import qs.modules.ii.focusMode
import qs.modules.ii.guide
import qs.modules.ii.nightServer
import qs.modules.ii.lock
import qs.modules.ii.mediaControls
import qs.modules.ii.notificationPopup
import qs.modules.ii.onScreenDisplay
import qs.modules.ii.onScreenKeyboard
import qs.modules.ii.polkit
import qs.modules.ii.regionSelector
import qs.modules.ii.screenCorners
import qs.modules.ii.screenTranslator
import qs.modules.ii.sessionScreen
import qs.modules.ii.setupSwitcher
import qs.modules.ii.sidebarLeft
import qs.modules.ii.sidebarRight
import qs.modules.ii.openWith
import qs.modules.ii.overlay
import qs.modules.ii.verticalBar
import qs.modules.ii.wallpaperSelector

Scope {
    // The current setup's own panels (services/Setups.qml). One named bar, dock, dashboard, notifications, osd or media
    // stands in for the usual one; any other name is an addition.
    Instantiator {
        model: Setups.partNames
        delegate: LazyLoader { // each on its own: a mix changes one part and the others stay as they are
            required property string modelData
            readonly property string file: Config.ready && GlobalStates.desktopGateOpen ? Setups.part(modelData) : ""
            onFileChanged: { active = false; if (file !== "") { source = file; active = true; } }
        }
    }
    PanelLoader { extraCondition: !Config.options.bar.vertical && !Setups.has("bar"); component: Bar {} }
    PanelLoader { extraCondition: !Setups.has("dashboard"); component: StandaloneDashboard {} }
    PanelLoader { component: Background {} }
    PanelLoader { component: BarTips {} } // the buttons of the title bars
    PanelLoader { component: Cheatsheet {} }
    PanelLoader { component: CaptureBar {} } // SUPER+SHIFT+5 screenshot / recording toolbar
    PanelLoader { component: DisplayModePanel {} }
    PanelLoader { extraCondition: Config.options.dock.enable && !Setups.has("dock"); component: Dock {} }
    PanelLoader { component: FocusMode {} }
    PanelLoader { component: Guide {} } // SUPER+H
    PanelLoader { component: NightServer {} }
    PanelLoader { ungated: true; component: Lock {} }
    PanelLoader { extraCondition: !Setups.has("media"); component: MediaControls {} }
    PanelLoader { extraCondition: !Setups.has("notifications"); component: NotificationPopup {} }
    PanelLoader { extraCondition: !Setups.has("osd"); component: OnScreenDisplay {} }
    PanelLoader { component: OnScreenKeyboard {} }
    PanelLoader { component: Apps {} } // the window "Install apps"
    PanelLoader { component: OpenWith {} } // nexus-open: a file or link without a program
    PanelLoader { component: Overlay {} }
    PanelLoader { component: Polkit {} }
    PanelLoader { component: RegionSelector {} }
    PanelLoader { component: ScreenCorners {} }
    PanelLoader { component: ScreenTranslator {} }
    PanelLoader { component: SessionScreen {} }
    PanelLoader { component: SetupSwitcher {} } // SUPER+SHIFT+W
    PanelLoader { extraCondition: Config.options.sidebar.left?.enable ?? false; component: SidebarLeft {} } // off by default
    PanelLoader { extraCondition: Config.options.sidebar.right?.enable ?? false; component: SidebarRight {} } // Dashboard instead
    PanelLoader { extraCondition: Config.options.bar.vertical && !Setups.has("bar"); component: VerticalBar {} }
    PanelLoader { component: WallpaperSelector {} }
}
