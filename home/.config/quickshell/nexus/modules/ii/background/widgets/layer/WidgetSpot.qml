import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.motion
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.place
import "../place/place.js" as Place

// One widget on the screen's widget surface (WidgetLayer.qml), with the outline of where it will land and its note.
// As large as the screen, so the widget's x and y are screen coordinates; it takes no input itself.
Item {
    id: spot
    required property string uid
    required property string type
    property var bgScreen: null
    property bool desktopShown: true        // no window at all
    property var windows: null              // those over the desktop, null: nothing of it is shown
    property bool ready: false              // the surface is on the screen
    readonly property Item w: loader.item
    readonly property var session: WidgetRegistry.session
    readonly property bool mine: session.on && session.uid === uid && session.screenName === (bgScreen?.name ?? "")
    readonly property bool byKeys: mine && session.mode === "keys"
    readonly property bool lifted: (w?.moving ?? false) || byKeys
    width: parent?.width ?? 0
    height: parent?.height ?? 0
    z: lifted ? 2 : settle.running ? 1 : 0  // the carried one is above its neighbours until it has settled
    Timer { id: settle; interval: 800 }
    onLiftedChanged: if (!lifted) settle.restart()

    // where it takes the pointer: its place, not its animated position
    Item { id: hit; x: (spot.w?.targetX ?? 0) - 6; y: (spot.w?.targetY ?? 0) - 6; width: spot.w && !spot.leaving ? spot.w.width + 12 : 0; height: spot.w && !spot.leaving ? spot.w.height + 12 : 0 }
    readonly property Region hitRegion: Region { item: hit }

    // Added now (not at login): it is seen growing in. Removed: the other way.
    readonly property bool leaving: WidgetRegistry.leaving[uid] !== undefined
    property bool arrived: !WidgetRegistry.started
    property real presence: arrived && !leaving ? 1 : 0
    Behavior on presence { Anim { type: spot.leaving ? Anim.EmphasizedAccel : Anim.EmphasizedDecel } }
    onReadyChanged: if (ready) arrived = true
    Component.onCompleted: if (ready) arrived = true

    DropOutline {
        session: spot.session
        shown: spot.mine
        radius: spot.w?.look.radius ?? 0
    }
    Item {
        anchors.fill: parent
        opacity: spot.presence
        transform: Scale {
            origin.x: (spot.w?.targetX ?? 0) + (spot.w?.width ?? 0) / 2; origin.y: (spot.w?.targetY ?? 0) + (spot.w?.height ?? 0) / 2
            xScale: 0.85 + 0.15 * spot.presence; yScale: xScale
        }
        RegistryWidgetLoader {
            id: loader
            instanceUid: spot.uid
            instanceType: spot.type
            bgScreen: spot.bgScreen
            desktopShown: spot.desktopShown
            inView: spot.desktopShown || (spot.windows !== null && spot.w !== null && Place.inView({ x: spot.w.targetX, y: spot.w.targetY, w: spot.w.width, h: spot.w.height }, spot.windows))
        }
    }
    NoteLine { // what the keys do, or why nothing changed
        text: spot.byKeys ? Translation.tr("Arrows move · + and − change the size · Enter places · Esc cancels")
            : WidgetRegistry.note?.uid === spot.uid ? WidgetRegistry.note.text : ""
        visible: text !== "" && spot.w !== null
        readonly property real under: (spot.w?.targetY ?? 0) + (spot.w?.height ?? 0) + 8
        x: Math.max(16, Math.min(spot.width - width - 16, (spot.w?.targetX ?? 0) + ((spot.w?.width ?? 0) - width) / 2))
        y: under + height > spot.height - 16 ? (spot.w?.targetY ?? 0) - height - 8 : under
    }
}
