// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/nihil/dock/NihilDock.qml): a small sheet of glass with the apps, and the key to all of them at its end.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.services
import qs.services.core
import qs.modules.common
import qs.modules.common.motion
import qs.modules.ii.dock
import "../shared"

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
                WlrLayershell.namespace: "nexus-setup-dock-blur"
                Item {
                    id: dock
                    readonly property int places: appList.keys.length + 1
                    readonly property real fit: Math.floor((win.screen.width - 112 - 10 * places) / places) - 4 // with many apps the icons shrink until all are on the screen
                    readonly property real icon: Math.max(16, Math.min(fit, Math.max(28, Math.min(60, Config.options.dock.height * 0.58))))
                    readonly property real tall: icon + 20
                    readonly property real full: tall + 10
                    property real gone: win.out ? 0 : 1
                    width: row.width + 28
                    height: win.out ? full : 6
                    anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                    Behavior on gone { Anim { type: Anim.SlowSpatial } }
                    Behavior on width { Anim { type: Anim.DefaultSpatial } }
                    Glass {
                        y: dock.height - dock.full + (dock.full + 30) * dock.gone
                        width: parent.width; height: dock.tall
                        radius: 20
                        visible: dock.gone < 0.99
                        Row {
                            id: row
                            x: 14
                            y: 8
                            height: dock.icon + 6
                            spacing: 10
                            Repeater {
                                model: ScriptModel { values: appList.keys }
                                Slot {
                                    id: place
                                    required property string modelData
                                    key: modelData
                                    DockIcon { width: dock.icon; height: width; anchors.centerIn: parent; restSize: width; maxSize: width; source: appList?.icon(place.app) ?? ""; dark: Look.dark }
                                }
                            }
                            Rectangle { width: 1; height: dock.icon * 0.55; y: (dock.icon - height) / 2; color: Look.fillHover }
                            Slot { name: Translation.tr("Apps"); onUsed: Desk.used ? Desk.flip(win.screen?.name ?? "", "apps") : Hyprland.dispatch('hl.dsp.global("spotlight:apps")'); Icon { anchors.centerIn: parent; text: "apps"; size: dock.icon * 0.5 } }
                        }
                    }
                }
                DockTip {
                    panel: win
                    width: words.implicitWidth + 24; height: 28; radius: 14
                    color: Qt.alpha(Look.ground, 0.92)
                    Words { id: words; anchors.centerIn: parent; text: win.overName; size: 12.5 }
                }
                component Slot: DockSlot { panel: win; icon: dock.icon; mark: Look.second; markFocused: Look.ink }
            }
        }
    }
}
