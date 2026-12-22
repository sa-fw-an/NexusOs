import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

Item {
    id: root
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(root.QsWindow.window?.screen)
    readonly property Toplevel activeWindow: ToplevelManager.activeToplevel

    property string activeWindowAddress: `0x${activeWindow?.HyprlandToplevel?.address}`
    property bool focusingThisMonitor: HyprlandData.activeWorkspace?.monitor == monitor?.name
    // look the monitor up by id; monitors[id] indexed the array by the Hyprland id, which is not the
    // array position once an output has been unplugged / re-added (RDP headless outputs get new ids), so the
    // label fell back to "Workspace N" with windows open
    property var biggestWindow: HyprlandData.biggestWindowForWorkspace(HyprlandData.monitors.find(m => m.id === root.monitor?.id)?.activeWorkspace?.id)

    implicitWidth: 160 // preferred; the bar fills it (Layout.fillWidth) and both copies fill it

    // port of caelestia-dots/shell modules/bar/components/ActiveWindow.qml (GPL-3.0): two copies of
    // the label crossfade on a focus change (DefaultEffects); a small edit (Levenshtein <= 2, e.g. a terminal
    // title updating while typing) swaps without a fade, so the label never flickers
    function levenshteinGreaterThan(first: string, second: string, threshold: int): bool {
        if (Math.abs(first.length - second.length) > threshold)
            return true;
        if (first === second)
            return false;

        const rows = first.length;
        const columns = second.length;
        const beyond = threshold + 1;

        let previous = new Array(columns + 1).fill(beyond);
        let current = new Array(columns + 1).fill(beyond);

        for (let j = 0; j <= Math.min(columns, threshold); j++)
            previous[j] = j;

        for (let i = 1; i <= rows; i++) {
            const start = Math.max(1, i - threshold);
            const end = Math.min(columns, i + threshold);

            current[0] = Math.min(i, beyond);
            if (start > 1)
                current[start - 1] = beyond;

            let minDistance = current[0];

            for (let j = start; j <= end; j++) {
                const substitutionCost = first[i - 1] === second[j - 1] ? 0 : 1;
                current[j] = Math.min(current[j - 1] + 1, previous[j] + 1, previous[j - 1] + substitutionCost);
                minDistance = Math.min(minDistance, current[j]);
            }

            if (minDistance > threshold)
                return true;

            if (end < columns)
                current[end + 1] = beyond;

            const swap = previous;
            previous = current;
            current = swap;
        }

        return previous[columns] > threshold;
    }


    // the app's name (desktop entry, like the Dock and macOS's menu bar), not its raw app ID
    function appName(id: string): string {
        if (!id) return "";
        if (id === "org.quickshell") return "NexusOS";
        return DesktopEntries.heuristicLookup(id)?.name ?? id;
    }
    readonly property string appText: root.focusingThisMonitor && root.activeWindow?.activated && root.biggestWindow ?
        root.appName(root.activeWindow?.appId ?? "") : (root.biggestWindow?.class ? root.appName(root.biggestWindow.class) : "NexusOS")
    readonly property string titleText: root.focusingThisMonitor && root.activeWindow?.activated && root.biggestWindow ?
        (root.activeWindow?.title ?? "") : ((root.biggestWindow?.title) ?? Translation.tr("Desktop %1").arg(monitor?.activeWorkspace?.id ?? 1)) // the word the workspace dots, Mission and the Dock use (it read "Desktop / Workspace 1")
    property int current: 0
    property bool animateChange: false
    property var shown: [{ app: root.appText, title: root.titleText }, { app: "", title: "" }]
    function update() {
        const cur = root.shown?.[root.current];
        if (!cur) return; // change handlers can run before `shown` is initialised
        if (cur.app === root.appText && cur.title === root.titleText) return;
        root.animateChange = cur.app !== root.appText || root.levenshteinGreaterThan(cur.title, root.titleText, 2);
        if (!root.animateChange) {
            const s = root.shown.slice(); s[root.current] = { app: root.appText, title: root.titleText }; root.shown = s;
            return;
        }
        const next = 1 - root.current;
        const s = root.shown.slice(); s[next] = { app: root.appText, title: root.titleText }; root.shown = s;
        root.current = next;
    }
    onAppTextChanged: root.update()
    onTitleTextChanged: root.update()

    // a cut window title shows in full after 600 ms of hover (GNOME top bar app menu / macOS)
    HoverHandler { id: titleHover }
    property bool tipArmed: false
    Connections { target: titleHover; function onHoveredChanged() { root.tipArmed = false; } }
    Timer {
        running: titleHover.hovered && !root.tipArmed && (titleCopies.itemAt(root.current)?.cut ?? false)
        interval: 600
        onTriggered: root.tipArmed = true
    }
    PopupToolTip {
        extraVisibleCondition: root.tipArmed && titleHover.hovered
        anchorEdges: Edges.Bottom
        text: root.shown[root.current]?.title ?? ""
    }

    Repeater {
        id: titleCopies
        model: 2
        ColumnLayout {
            required property int index
            readonly property bool cut: titleLabel.truncated
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: -4
            opacity: root.current === index ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { enabled: root.animateChange; Anim { type: Anim.DefaultEffects } }

            StyledText {
                Layout.fillWidth: true
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
                elide: Text.ElideRight
                text: root.shown[index]?.app ?? ""
            }

            StyledText {
                id: titleLabel
                Layout.fillWidth: true
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer0
                elide: Text.ElideRight
                text: root.shown[index]?.title ?? ""
            }
        }
    }
}
