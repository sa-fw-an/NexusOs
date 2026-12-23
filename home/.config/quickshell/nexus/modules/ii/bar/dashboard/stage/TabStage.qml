import QtQuick
import qs.modules.common
import qs.modules.common.motion

/**
 * The page area of the Dashboard. A new page is built unseen beside the one on screen, a little per frame, so nothing
 * stalls, and drawn a few frames at an opacity nobody can see, because the first drawing of text and shapes takes one
 * long frame; then the old one fades (90 ms), the new one rises in and the old one is unloaded. `homeTab` is the exception:
 * it takes longest to build and people come back to it, so it stays once it was shown.
 * A change during a change ends the running one first.
 *   TabStage { tab: "media"; pages: name => Component; animate: panel is open and at rest }
 */
Item {
    id: stage
    property string tab: ""
    property string homeTab: "overview"
    property var pages: null
    property bool animate: false
    property Loader current: a
    property Loader pending: null
    readonly property Item item: stage.current.item
    readonly property int status: stage.current.status

    function drop(slot) {
        if (!slot) return;
        slot.opacity = 0;
        if (slot !== home) slot.name = "";
    }

    Component.onCompleted: { // the first page is built with the panel; from then on the names are only set here
        if (stage.tab === stage.homeTab) { stage.current = home; home.name = stage.tab; }
        a.name = stage.current === a ? stage.tab : "";
        stage.current.opacity = 1;
    }
    onTabChanged: {
        if (!stage.ready) return;
        firstDraw.stop();
        if (change.running) change.complete();
        const before = stage.pending;
        stage.pending = null;
        const to = stage.tab === stage.current.name ? null : stage.tab === stage.homeTab ? home : stage.current === a ? b : a;
        if (before && before !== to) stage.drop(before);
        if (!to) return;
        if (!stage.item || !stage.animate || Appearance.reduceMotion) {
            const old = stage.current;
            to.asynchronous = false;
            to.name = stage.tab;
            to.y = 0;
            to.opacity = 1;
            stage.current = to;
            stage.drop(old);
            return;
        }
        stage.pending = to;
        to.opacity = 0;
        to.asynchronous = true;
        to.name = stage.tab;
        stage.arrive(to);
    }
    readonly property bool ready: stage.current.name !== ""
    function arrive(slot) {
        if (slot !== stage.pending || slot.status !== Loader.Ready || slot.name !== stage.tab) return;
        slot.y = 8;
        slot.opacity = 0.002; // Qt draws nothing under 0.001
        firstDraw.left = 3;
        firstDraw.start();
    }
    FrameAnimation {
        id: firstDraw
        property int left: 0
        onTriggered: if (--left <= 0) { stop(); stage.show(stage.pending); }
    }
    function show(slot) {
        if (!slot) return;
        stage.pending = null;
        change.from = stage.current;
        change.to = slot;
        stage.current = slot;
        change.restart();
    }

    SequentialAnimation {
        id: change
        property Loader from: null
        property Loader to: null
        ParallelAnimation {
            Anim { target: change.from; property: "opacity"; to: 0; type: Anim.FastEffects; baseDuration: 90 }
            SequentialAnimation {
                PauseAnimation { duration: Appearance.animation.motion.scaled(50) }
                ParallelAnimation {
                    Anim { target: change.to; property: "opacity"; to: 1; type: Anim.DefaultEffects }
                    Anim { target: change.to; property: "y"; to: 0; type: Anim.EmphasizedDecel; baseDuration: 220 }
                }
            }
        }
        ScriptAction { script: stage.drop(change.from) }
    }

    Loader {
        id: home
        property string name: stage.tab === stage.homeTab ? stage.tab : ""
        sourceComponent: name === "" ? null : stage.pages(name)
        width: stage.width; height: stage.height
        opacity: 0
        visible: stage.current === home || opacity > 0
        enabled: stage.current === home
        asynchronous: false
        onLoaded: stage.arrive(home)
    }
    Loader {
        id: a
        property string name: stage.tab === stage.homeTab ? "" : stage.tab
        sourceComponent: name === "" ? null : stage.pages(name)
        width: stage.width; height: stage.height
        opacity: 0
        enabled: stage.current === a
        asynchronous: false
        onLoaded: stage.arrive(a)
    }
    Loader {
        id: b
        property string name: ""
        sourceComponent: name === "" ? null : stage.pages(name)
        width: stage.width; height: stage.height
        opacity: 0
        enabled: stage.current === b
        asynchronous: false
        onLoaded: stage.arrive(b)
    }
}
