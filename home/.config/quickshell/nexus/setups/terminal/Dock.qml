// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/ansi/dock/AnsiDock.qml): the apps in a small frame, their icons in cells.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs
import qs.services
import qs.services.core
import qs.modules.common
import qs.modules.common.motion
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
                    Rectangle {
                        y: dock.height - dock.full + (dock.full + 30) * dock.gone
                        width: parent.width; height: dock.tall
                        color: Tui.ground
                        visible: dock.gone < 0.99
                        Rectangle { anchors { fill: parent; margins: 4 } radius: 7; color: "transparent"; border.width: 1; border.color: Tui.line }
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
                                    Pixels { width: cells * 2; height: width; anchors.centerIn: parent; cells: Math.round(dock.icon * 0.42); source: appList?.icon(place.app) ?? "" }
                                }
                            }
                            Rectangle { width: 1; height: dock.icon * 0.55; y: (dock.icon - height) / 2; color: Tui.line }
                            Slot { name: Translation.tr("Apps"); onUsed: Hyprland.dispatch('hl.dsp.global("spotlight:apps")'); T { anchors.centerIn: parent; text: "[+]"; color: Tui.soft } }
                        }
                    }
                }
                DockTip {
                    panel: win
                    width: words.implicitWidth + 24; height: 26; border.width: 1; border.color: Tui.line
                    color: Tui.ground
                    T { id: words; anchors.centerIn: parent; text: win.overName }
                }
                component Slot: DockSlot { panel: win; icon: dock.icon; mark: Tui.dim; markFocused: Tui.accent; markHeight: 3; markRadius: 0 }
            }
        }
    }
}
