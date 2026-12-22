pragma Singleton
import qs.modules.common.widgets
import QtQuick
import Quickshell

/**
 * NexusOS morph-state vocabulary (DESIGN.md backlog #3): one shape per meaning, shared by the island,
 * the bar, the Dashboard, desktop widgets and the lock screen, so a shape alone says what happened.
 *
 *   good          Sunny          done / healthy / unlocked / connected
 *   notification  Clover4Leaf    someone or something wants attention (messages, logins)
 *   busy          Puffy          working: downloading, fetching, connecting
 *   progress      Pill           a level or a countdown (volume, brightness, timer)
 *   charging      Cookie9Sided   power coming in
 *   alert         SoftBurst      something went wrong or went down
 *   idle          Circle         nothing to say (the resting badge; every morph starts here)
 *
 * Use: `MaterialShape { shape: Shapes.of("busy") }` or `Shapes.forEvent(ev)` for island events.
 */
Singleton {
    id: root
    readonly property var vocabulary: ({
        good: MaterialShape.Shape.Sunny,
        notification: MaterialShape.Shape.Clover4Leaf,
        busy: MaterialShape.Shape.Puffy,
        progress: MaterialShape.Shape.Pill,
        charging: MaterialShape.Shape.Cookie9Sided,
        alert: MaterialShape.Shape.SoftBurst,
        idle: MaterialShape.Shape.Circle
    })
    function of(state) { return root.vocabulary[state] ?? MaterialShape.Shape.Circle; }

    // the state an island event stands for (an explicit ev.state wins)
    function stateOf(ev) {
        if (!ev) return "idle";
        if (ev.state) return ev.state;
        if (ev.accent === "error") return "alert";
        switch (ev.kind) {
        case "power": return ev.fill === true || ev.icon === "bolt" ? "charging" : "good";
        case "timer": return ev.value === -1 ? "idle" : "progress";
        case "volume": case "brightness": return "progress";
        case "download": return ev.value === -2 ? "busy" : "good";
        case "auth": return "good";
        case "notification": case "ssh": return "notification";
        case "rdp": case "tunnel": return ev.accent === "secondary" ? "idle" : "good";
        }
        return ev.slider === true ? "progress" : "notification";
    }
    function forEvent(ev) { return root.of(root.stateOf(ev)); }
}
