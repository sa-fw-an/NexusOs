pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.services.dashboard
import qs.services.gameMode
import qs.modules.common
import qs.modules.common.motion
import qs.modules.ii.bar.dashboard
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Bluetooth
import qs.modules.common.act

// The Dashboard's quick toggles, in the user's order (TileCatalog). Three rows show; more scroll by whole rows, so the
// notifications below keep their room. Arrow keys move between tiles (GNOME Quick Settings grid).
Item {
    id: root
    signal openPicker(string kind) // "wifi" | "bt" | "tiles"
    signal openMenu(var entries, Item from, real x, real y)
    readonly property int gap: Appearance.spacing.s
    readonly property int tileH: Appearance.room(56)
    readonly property int rows: Math.ceil(TileCatalog.ids.length / 2)
    readonly property int shownRows: Math.min(3, root.rows)
    implicitHeight: root.shownRows > 0 ? root.shownRows * (root.tileH + root.gap) - root.gap : 0

    // a tile's action needs the screen: close the Dashboard first, act once it is gone (this item is gone by then too)
    function afterClose(cmd, fail) {
        Dashboard.hide();
        Act.shell(`sleep 0.4; exec ${cmd}`, fail);
    }
    function tileMenu(id) {
        return (id === "wifi" ? [{ icon: "wifi_find", label: Translation.tr("Choose a network"), act: () => root.openPicker("wifi") }]
            : id === "bluetooth" ? [{ icon: "bluetooth_searching", label: Translation.tr("Choose a device"), act: () => root.openPicker("bt") }]
            : id === "dnd" ? Notifications.dndEntries()
            : id === "music" ? [{ icon: "swap_horiz", label: SongRec.monitorSource === SongRec.MonitorSource.Monitor ? Translation.tr("Listen to the microphone") : Translation.tr("Listen to this computer"), act: () => SongRec.toggleMonitorSource() }]
            : []).concat([
                { icon: "visibility_off", label: Translation.tr("Remove from here"), act: () => TileCatalog.setShown(id, false) },
                { icon: "edit", label: Translation.tr("Edit quick toggles"), act: () => root.openPicker("tiles") }]);
    }
    function tileAt(i) { return grid.itemAtIndex(i)?.item ?? null; } // checks

    GridView {
        id: grid
        width: root.width + root.gap
        height: root.height + (root.shownRows > 0 ? root.gap : 0)
        cellWidth: width / 2
        cellHeight: root.tileH + root.gap
        interactive: root.rows > 3
        clip: interactive
        snapMode: GridView.SnapToRow
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: 2000
        model: ScriptModel { values: TileCatalog.ids }
        // tiles changed in the editor glide to their new place
        move: Transition { Anim { properties: "x,y"; type: Anim.Standard } }
        displaced: Transition { Anim { properties: "x,y"; type: Anim.Standard } Anim { property: "opacity"; to: 1; type: Anim.FastEffects } }
        add: Transition { Anim { property: "opacity"; from: 0; to: 1; type: Anim.DefaultEffects } }
        remove: Transition { Anim { property: "opacity"; to: 0; type: Anim.FastEffects } }
        delegate: Loader {
            id: cell
            required property string modelData
            required property int index
            width: grid.cellWidth - root.gap
            height: root.tileH
            sourceComponent: root.tiles[cell.modelData]
            Connections {
                target: cell.item
                function onActiveFocusChanged() { if (cell.item.activeFocus) grid.positionViewAtIndex(cell.index, GridView.Contain); }
                function onMenuRequested(x, y) { root.openMenu(root.tileMenu(cell.modelData), cell.item, x, y); }
            }
            Keys.onPressed: event => {
                const on = Translation.rightToLeft ? -1 : 1;
                const step = ({ [Qt.Key_Left]: -on, [Qt.Key_Right]: on, [Qt.Key_Up]: -2, [Qt.Key_Down]: 2 })[event.key] ?? 0;
                const to = step !== 0 ? grid.itemAtIndex(cell.index + step)?.item : null;
                if (!to) return;
                to.forceActiveFocus(Qt.TabFocusReason);
                event.accepted = true;
            }
        }
    }
    ScrollBar { // in the panel's margin, only when there are more rows
        visible: grid.interactive
        policy: ScrollBar.AlwaysOn
        orientation: Qt.Vertical
        x: root.width + 5
        height: root.height
        width: 4
        padding: 0
        size: grid.visibleArea.heightRatio
        position: grid.visibleArea.yPosition
        onPositionChanged: if (pressed) grid.contentY = position * grid.contentHeight
        contentItem: Rectangle { implicitWidth: 4; radius: 2; color: Appearance.colors.colOutlineVariant }
        background: null
    }

    component Tile: DashTile {
        width: parent?.width ?? 0
        height: root.tileH
        hasMenu: true
    }
    readonly property var tiles: ({ wifi: wifiC, bluetooth: btC, night: nightC, awake: awakeC, dark: darkC, dnd: dndC, sound: soundC, mic: micC,
        game: gameC, project: projectC, snip: snipC, picker: pickerC, music: musicC, keyboard: keyboardC })

    Component {
        id: wifiC
        Tile {
            hasMore: Network.wifiEnabled
            onMoreClicked: root.openPicker("wifi")
            icon: Network.wifiEnabled ? "wifi" : Network.known ? "wifi_off" : "signal_wifi_statusbar_null"
            title: "Wi-Fi"
            subtitle: !Network.known ? "…" : !Network.wifiEnabled ? Translation.tr("Off") : Network.wifiStatus === "connecting" ? Translation.tr("Connecting…")
                : Network.wifiStatus === "hotspot" ? Translation.tr("Hotspot on")
                : Network.wifiStatus === "portal" ? Translation.tr("Sign in") : Network.wifiStatus === "limited" ? Translation.tr("No internet") // short: with the name it was cut
                : Network.wifiName !== "" ? Network.wifiName
                : Network.wifiStatus === "disconnected" ? Translation.tr("No network") : Translation.tr("On")
            on: Network.wifiEnabled
            // turning off cuts SSH / Remote Desktop: the picker opens and asks (Network.enableWifi)
            onClicked: {
                if (Network.wifiStatus === "portal") { Network.openPublicWifiPortal(); Dashboard.hide(); }
                else if (!Network.toggleWifi()) root.openPicker("wifi");
            }
        }
    }
    Component {
        id: btC
        Tile {
            icon: BluetoothStatus.connected ? "bluetooth_connected" : BluetoothStatus.enabled ? "bluetooth" : "bluetooth_disabled"
            title: "Bluetooth"
            // the device with the lowest battery comes first: "80% · Headphones"
            subtitle: BluetoothStatus.lowestBattery ? `${BluetoothStatus.lowestBattery.percent}% · ${BluetoothStatus.lowestBattery.name}`
                : BluetoothStatus.connected ? (BluetoothStatus.connectedDevices[0]?.name ?? "") : BluetoothStatus.enabled ? Translation.tr("On") : Translation.tr("Off")
            on: BluetoothStatus.enabled
            enabled: BluetoothStatus.available
            hasMore: BluetoothStatus.enabled
            onMoreClicked: root.openPicker("bt")
            onClicked: if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled
        }
    }
    Component {
        id: nightC
        Tile {
            icon: "nightlight"
            title: Translation.tr("Night light")
            subtitle: on ? Translation.tr("On") : Translation.tr("Off")
            on: Hyprsunset.temperatureActive
            onClicked: Hyprsunset.toggleTemperature()
        }
    }
    Component {
        id: awakeC
        Tile {
            icon: "coffee"
            title: Translation.tr("Awake")
            subtitle: on ? Translation.tr("On") : Translation.tr("Off")
            on: Idle.inhibit
            onClicked: Idle.toggleInhibit()
        }
    }
    Component {
        id: darkC
        Tile {
            icon: "contrast"
            title: Translation.tr("Dark mode")
            subtitle: on ? Translation.tr("On") : Translation.tr("Off")
            on: Appearance.m3colors.darkmode
            onClicked: MaterialThemeLoader.toggleLightDark()
        }
    }
    Component {
        id: dndC
        Tile {
            icon: on ? "notifications_off" : "notifications"
            title: Translation.tr("Do not disturb")
            subtitle: !on ? Translation.tr("Off") : Notifications.dndUntil > 0 ? Translation.tr("Until %1").arg(DateTime.untilText(Notifications.dndUntil)) : Translation.tr("On")
            on: Notifications.silent
            onClicked: Notifications.setDnd(!Notifications.silent, 0)
        }
    }
    Component {
        id: soundC
        Tile {
            icon: on ? "volume_up" : "volume_off"
            title: Translation.tr("Sound")
            subtitle: !Audio.sink ? Translation.tr("No speaker") : on ? Translation.tr("On") : Translation.tr("Muted")
            enabled: Audio.sink !== null
            on: !(Audio.sink?.audio?.muted ?? true)
            onClicked: Audio.toggleMute()
        }
    }
    Component {
        id: micC
        Tile {
            icon: on ? "mic" : "mic_off"
            title: Translation.tr("Microphone")
            subtitle: !Audio.source ? Translation.tr("No microphone") : !Audio.mic ? Translation.tr("Unknown") : on ? Translation.tr("On") : Translation.tr("Muted")
            enabled: Audio.mic !== null
            on: !(Audio.mic?.muted ?? true)
            onClicked: Audio.toggleMicMute()
        }
    }
    Component {
        id: gameC
        Tile {
            icon: "gamepad"
            title: Translation.tr("Game mode")
            subtitle: on ? Translation.tr("Effects off") : Translation.tr("Off")
            on: GameMode.on
            onClicked: GameMode.toggle()
        }
    }
    Component {
        id: projectC
        Tile {
            icon: "screen_share"
            title: Translation.tr("Project")
            subtitle: DisplayMode.hasExternal ? (DisplayMode.modeLabel(DisplayMode.current) || Translation.tr("Displays")) : Translation.tr("No second screen")
            on: DisplayMode.hasExternal && DisplayMode.current !== "internal" && DisplayMode.current !== ""
            onClicked: root.afterClose("qs -c nexus ipc call displayMode open", Translation.tr("Couldn't open the display choices"))
        }
    }
    Component {
        id: snipC
        Tile {
            icon: "screenshot_region"
            title: Translation.tr("Screen snip")
            onClicked: root.afterClose("qs -c nexus ipc call region screenshot", Translation.tr("Couldn't take a screenshot"))
        }
    }
    Component {
        id: pickerC
        Tile {
            icon: "colorize"
            title: Translation.tr("Colour picker")
            onClicked: root.afterClose("sh -c 'hyprpicker -a || [ $? -eq 2 ]'", Translation.tr("Couldn't start the colour picker"))
        }
    }
    Component {
        id: musicC
        Tile {
            icon: on ? "music_cast" : "music_note"
            title: Translation.tr("Identify music")
            subtitle: on ? Translation.tr("Listening…") : SongRec.monitorSource === SongRec.MonitorSource.Monitor ? Translation.tr("This computer") : Translation.tr("Microphone")
            on: SongRec.running
            onClicked: SongRec.toggleRunning()
        }
    }
    Component {
        id: keyboardC
        Tile {
            icon: on ? "keyboard_hide" : "keyboard"
            title: Translation.tr("On-screen keyboard")
            subtitle: on ? Translation.tr("On") : Translation.tr("Off")
            on: GlobalStates.oskOpen
            onClicked: GlobalStates.oskOpen = !GlobalStates.oskOpen
        }
    }
}
