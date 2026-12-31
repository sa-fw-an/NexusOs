// From caelestia-dots/shell, modules/bar/popouts (Wrapper.qml, ClipWrapper.qml, Content.qml), GPL-3.0.
pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.motion
import qs.modules.ii.bar.dashboard
import QtQuick
import Quickshell.Services.SystemTray
import "."

// What flows out of the bar next to the hovered icon. One shape for all: it moves and changes its size to the next one.
Item {
    id: root
    required property string screenName
    property real topEdge: 10
    property real bottomEdge: 1070
    property string name: ""
    property SystemTrayItem trayItem: null
    property int trayShown: 7 // so many have a place in the bar
    property real centre: 0
    property bool open: false
    property real offset: root.open ? 0 : 1
    readonly property bool shown: root.offset < 1
    property matrix4x4 matrix
    transform: Matrix4x4 { matrix: root.matrix }
    visible: root.shown
    onShownChanged: if (!root.shown) { root.name = ""; root.trayItem = null; }

    readonly property Item page: loader.item
    // a password is being typed: it stays until that is done
    readonly property Item keysAt: root.Window.activeFocusItem
    readonly property bool typing: {
        if (!root.open || root.keysAt?.cursorPosition === undefined || !root.keysAt.visible) return false;
        for (let i = root.keysAt; i; i = i.parent) if (i === root) return true;
        return false;
    }
    onTypingChanged: if (root.typing) closing.stop()
    Keys.onEscapePressed: root.close()
    readonly property real pad: 20
    width: root.goalWidth
    height: root.goalHeight
    property real goalWidth: 200
    property real goalHeight: 120
    readonly property real pageWidth: root.page ? root.page.implicitWidth + 2 * root.pad : 0
    readonly property real pageHeight: root.page ? root.page.implicitHeight + 2 * root.pad : 0
    onPageWidthChanged: if (root.pageWidth > 0) root.goalWidth = root.pageWidth
    onPageHeightChanged: if (root.pageHeight > 0) root.goalHeight = Math.min(root.pageHeight, root.bottomEdge - root.topEdge)
    y: Math.round(Math.max(root.topEdge, Math.min(root.bottomEdge - root.goalHeight, root.centre - root.goalHeight / 2)))
    readonly property bool travels: root.offset < 0.5
    Behavior on offset { Anim { type: Anim.DefaultSpatial } }
    Behavior on width { enabled: root.travels; Anim { type: Anim.DefaultSpatial } }
    Behavior on height { enabled: root.travels; Anim { type: Anim.DefaultSpatial } }
    Behavior on y { enabled: root.travels; Anim { type: Anim.DefaultSpatial } }

    function show(name: string, centre: real, trayItem: SystemTrayItem): void {
        if (root.typing) return;
        if (name === "") { root.leave(); return; }
        closing.stop();
        if (root.name !== name || root.trayItem !== trayItem) {
            root.trayItem = trayItem;
            root.name = name;
            flick.contentY = 0;
            fade.restart();
        }
        root.centre = centre;
        root.open = true;
    }
    function stay(): void { closing.stop(); }
    function leave(): void { if (root.open && !root.typing && !closing.running) closing.start(); }
    function close(): void { closing.stop(); root.open = false; }
    Timer { id: closing; interval: 220; onTriggered: root.open = false }

    Flickable { // the menu of an app can be longer than the screen
        id: flick
        anchors.fill: parent
        clip: true
        contentHeight: root.pageHeight
        interactive: root.pageHeight > root.goalHeight
        boundsBehavior: Flickable.StopAtBounds
        Loader {
            id: loader
            x: root.pad
            y: root.pad
            sourceComponent: ({ audio: audio, battery: battery, wifi: network, bt: bluetooth, tray: menu, more: rest })[root.name] ?? null
            Anim { id: fade; target: loader; property: "opacity"; from: 0; to: 1; type: Anim.SlowEffects }
        }
    }
    Component { id: audio; AudioPopout {} }
    Component { id: battery; BatteryPopout {} }
    Component { id: network; Picker { kind: "wifi" } }
    Component { id: bluetooth; Picker { kind: "bt" } }
    Component { id: menu; TrayMenu { item: root.trayItem; onDone: root.close() } }
    Component { id: rest; TrayRest { skip: root.trayShown; onDone: root.close(); onMenuWanted: item => root.show("tray", root.centre, item) } }
    component Picker: DashPicker { // the shared list, on this shape
        implicitWidth: Appearance.room(340)
        implicitHeight: Appearance.room(380)
        color: "transparent"
        onClosed: root.close()
    }
}
