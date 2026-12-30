pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.common
import qs.modules.common.motion

/**
 * The page area of the Dashboard. A new page comes in as a solid sheet over the old one, from the side its button lies on
 * (its edge moves, its text is readable from the first frame), so there is never an empty page nor two texts over each other.
 * A change during a change goes on from where the sheets are: going back pulls the upper sheet off again.
 *
 * Pages: `homeTab` stays once it was shown. The others are built one by one, unseen, while the panel is open and nothing
 * moves, the one under the pointer (`expect`) first, and drawn a few frames at an opacity nobody can see, because the first
 * drawing of text and shapes takes one long frame. A page that is off is invisible: nothing in it may run then (each page
 * goes by its `visible`). `keepMs` after the panel closed they are let go again, and not later: a window that opens goes
 * through everything in it before its first frame, 60 ms more with all pages.
 *
 *   TabStage { tab: "media"; names: [...]; pages: name => Component; shown: panel is open; animate: panel is open and at rest }
 *
 * The strip of pages with an order: Caelestia modules/dashboard/Content.qml. Provenance: ~/.config/nexusos/CREDITS.md.
 */
Item {
    id: stage
    property string tab: ""
    property string homeTab: "overview"
    property var names: []
    property var early: stage.names // those worth building before they are asked for
    property var pages: null
    property bool shown: false
    property bool animate: false
    property color ground: "transparent" // what lies under the pages: a moving sheet must hide the page below
    property int keepMs: 4000
    property bool ahead: true // build unseen pages before they are asked for; off: only the one under the pointer
    property string hinted: ""
    property var order: [] // the pages on screen, the lowest first
    property string pending: "" // chosen, but still being built
    property string currentName: ""
    readonly property Item currentSlot: stage.slotOf(stage.currentName)
    readonly property Item item: stage.currentSlot?.page ?? null
    readonly property int status: stage.currentSlot?.status ?? Loader.Null
    property bool started: false

    function slotOf(name) { return slots.itemAt(stage.names.indexOf(name)); }
    // as its button lies; one that is only in the list while it is open lies at the end
    function placeOf(name) { const i = stage.early.indexOf(name); return i < 0 ? stage.early.length : i; }
    function expect(name) { stage.hinted = name; }

    Component.onCompleted: { // the first page is built with the panel
        stage.started = true;
        stage.go();
    }
    onTabChanged: if (stage.started) stage.go()
    onShownChanged: if (stage.started && !stage.shown) stage.go() // closed before a chosen page was ready
    function go() {
        const to = stage.slotOf(stage.tab);
        if (!to) return;
        stage.pending = "";
        if (stage.tab === stage.currentName) return;
        if (!stage.item || !stage.animate || Appearance.reduceMotion) {
            to.build(false);
            for (const n of stage.order) if (n !== stage.tab) stage.slotOf(n).put(0);
            stage.order = [stage.tab];
            stage.currentName = stage.tab;
            to.put(1);
        } else if (to.drawn) stage.enter(to);
        else {
            stage.pending = stage.tab;
            to.build(true);
        }
    }
    function enter(to) {
        stage.pending = "";
        const at = stage.order.indexOf(to.modelData);
        if (at < 0) {
            to.fromBelow = stage.placeOf(to.modelData) > stage.placeOf(stage.currentName);
            stage.order = stage.order.concat([to.modelData]);
        } else for (const n of stage.order.slice(at + 1)) stage.slotOf(n).move(0); // still there underneath: take the others off
        stage.currentName = to.modelData;
        to.move(1);
    }
    function settled(slot) {
        const at = stage.order.indexOf(slot.modelData);
        if (at < 0) return;
        if (slot.reveal <= 0) stage.order = stage.order.filter(n => n !== slot.modelData);
        else {
            for (const n of stage.order.slice(0, at)) stage.slotOf(n).put(0);
            stage.order = stage.order.slice(at);
        }
    }

    // ---- building ahead: one page at a time, only while nothing moves
    property bool rested: false // the panel's own way in is over
    onAnimateChanged: if (!stage.animate) stage.rested = false
    Timer { running: stage.animate && !stage.rested; interval: 150; onTriggered: stage.rested = true }
    readonly property bool still: stage.animate && stage.rested && stage.order.length === 1 && stage.pending === ""
    property int loading: 0
    property int builds: 0 // pages there, home not counted
    property int ready: 0 // pages that can come in at once
    function next() {
        const missing = n => { const s = stage.slotOf(n); return s && !s.drawn; };
        if (stage.hinted !== "" && missing(stage.hinted)) return stage.hinted;
        return stage.ahead ? stage.early.find(missing) ?? "" : "";
    }
    Timer {
        running: stage.still && stage.loading === 0 && (stage.hinted !== "" || stage.ahead && stage.ready >= 0 && stage.early.some(n => stage.slotOf(n)?.drawn === false))
        interval: stage.hinted !== "" ? 1 : 120
        onTriggered: { const n = stage.next(); stage.hinted = ""; if (n !== "") stage.slotOf(n).build(true); }
    }
    Timer {
        running: !stage.shown && stage.builds > 0
        interval: stage.keepMs
        onTriggered: { for (const n of stage.names) if (n !== stage.homeTab && n !== stage.currentName) stage.slotOf(n).drop(); }
    }

    Repeater {
        id: slots
        model: stage.names
        // the panel is built a little per frame: the slots can come after the stage itself
        onItemAdded: (index, item) => { if (stage.started && item.modelData === stage.tab && stage.currentName !== stage.tab) stage.go(); }
        Item {
            id: slot
            required property string modelData
            required property int index
            readonly property Item page: loader.item
            readonly property int status: loader.status
            readonly property bool on: stage.order.indexOf(slot.modelData) >= 0
            property bool drawn: false // its first frames are over
            onDrawnChanged: stage.ready += slot.drawn ? 1 : -1
            property real reveal: 0
            property bool fromBelow: true
            function build(later) {
                loader.asynchronous = later; // turned off, a build that runs is finished at once
                if (loader.status === Loader.Ready) slot.warm(); // built while the panel closed, never drawn
                loader.active = true;
            }
            function warm() {
                if (slot.on || slot.drawn || !stage.animate) return; // shown at once, or the panel is gone
                firstDraw.left = 3;
                firstDraw.start();
            }
            function drop() { slot.drawn = false; loader.active = false; }
            function put(v) { sheet.stop(); slot.reveal = v; }
            function move(v) { sheet.to = v; sheet.restart(); }

            z: stage.order.indexOf(slot.modelData)
            width: stage.width
            readonly property bool moving: slot.on && slot.reveal < 1
            y: slot.moving && slot.fromBelow ? stage.height * (1 - slot.reveal) : 0
            height: slot.moving ? stage.height * slot.reveal : stage.height
            clip: slot.moving
            visible: slot.on || firstDraw.running
            enabled: stage.currentName === slot.modelData
            opacity: slot.on ? 1 : 0.002 // Qt draws nothing under 0.001

            Anim {
                id: sheet
                target: slot; property: "reveal"
                type: Anim.EmphasizedDecel; baseDuration: 240
                onFinished: stage.settled(slot)
            }
            Rectangle {
                visible: slot.moving
                width: stage.width; height: parent.height
                color: stage.ground
            }
            Loader {
                id: loader
                active: false
                width: stage.width; height: stage.height
                y: -slot.y + (slot.moving ? (slot.fromBelow ? 16 : -16) * (1 - slot.reveal) : 0) // the page itself hardly moves
                sourceComponent: stage.pages ? stage.pages(slot.modelData) : null
                onActiveChanged: if (slot.modelData !== stage.homeTab) stage.builds += active ? 1 : -1
                readonly property bool busy: active && status === Loader.Loading || firstDraw.running
                onBusyChanged: stage.loading += busy ? 1 : -1
                onLoaded: slot.warm()
            }
            onOnChanged: if (slot.on) { slot.drawn = true; firstDraw.stop(); }
            FrameAnimation {
                id: firstDraw
                property int left: 0
                onTriggered: {
                    if (--left > 0) return;
                    stop();
                    slot.drawn = true;
                    if (stage.pending === slot.modelData) stage.enter(slot);
                }
            }
        }
    }
}
