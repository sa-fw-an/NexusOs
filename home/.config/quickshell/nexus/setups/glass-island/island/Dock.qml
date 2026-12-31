// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/dock/IrisDock.qml): the apps in a wave of the lower edge. It sinks into the frame while windows need the room.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs
import qs.services
import qs.services.core
import qs.modules.common
import qs.modules.common.motion
import qs.modules.ii.dock
import ".."
import "../../shared"

Scope {
    DockApps { id: appList }
    DockCalls {}
    Variants {
        model: Config.options.dock.enable ? Screens.screens.filter(s => Config.options.dock.showOn !== "primary" || s.name === ActiveScreen.name) : []
        LazyLoader {
            id: slot
            required property var modelData
            active: !GlobalStates.screenLocked
            component: DockWindow {
                id: win
                screen: slot.modelData
                apps: appList
                dock: dock
                full: dock.full
                Look { id: look }
                Item {
                    id: dock
                    readonly property int places: appList.keys.length + 1
                    readonly property real fit: Math.floor((win.screen.width - 110 - 8 * places) / places) - 4 // with many apps the icons shrink until all are on the screen
                    readonly property real icon: Math.max(16, Math.min(fit, Math.max(30, Math.min(64, Config.options.dock.height * 0.68))))
                    readonly property real full: icon + 24
                    width: row.width + 34
                    height: win.out ? full : 8
                    anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                    Behavior on height { Anim { type: Anim.SlowSpatial } }
                    Behavior on width { Anim { type: Anim.DefaultSpatial } }
                    Bump { anchors.fill: parent; up: true; color: look.surface; flank: 34; corner: 20 }
                    Row {
                        id: row
                        x: 17
                        y: 7
                        height: dock.icon + 6
                        spacing: 8
                        opacity: win.out ? 1 : 0
                        Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                        Slot { name: Translation.tr("Apps"); onUsed: Hyprland.dispatch('hl.dsp.global("spotlight:apps")'); Symbol { look: look; anchors.centerIn: parent; text: "apps"; size: dock.icon * 0.62 } }
                        Rectangle { width: 1; height: dock.icon * 0.55; anchors.verticalCenter: parent.verticalCenter; color: look.fillHover }
                        Repeater {
                            model: ScriptModel { values: appList.keys }
                            Slot {
                                id: place
                                required property string modelData
                                key: modelData
                                DockIcon { width: dock.icon; height: width; anchors.centerIn: parent; restSize: width; maxSize: width; source: appList?.icon(place.app) ?? ""; dark: look.dark }
                            }
                        }
                    }
                }
                DockTip {
                    panel: win
                    gap: 8
                    width: words.implicitWidth + 24; height: 28; radius: 14
                    color: look.surface
                    Label { id: words; look: look; anchors.centerIn: parent; text: win.overName; size: 12.5 }
                }
                component Slot: DockSlot { panel: win; icon: dock.icon; mark: look.second; markFocused: look.accent }
            }
        }
    }
}
