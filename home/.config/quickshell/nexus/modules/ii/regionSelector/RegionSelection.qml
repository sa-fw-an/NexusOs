pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.act
import qs.modules.common.utils
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import qs.modules.common.motion
import qs.modules.ii.captureBar.flow
import QtQuick
import QtQuick.Shapes
import QtQuick.Controls
import Qt.labs.synchronizer
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: root
    visible: false
    color: "transparent"
    WlrLayershell.namespace: "quickshell:regionSelector"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.phase === RegionSelection.Phase.Post ? WlrKeyboardFocus.None : WlrKeyboardFocus.OnDemand
    exclusionMode: ExclusionMode.Ignore
    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }

    // Modes
    enum SnipAction { Copy, Edit, Search, CharRecognition, Record, RecordWithSound } 
    enum SelectionMode { RectCorners, Circle }
    enum Phase { Select, Post, Review }
    property var action: RegionSelection.SnipAction.Copy
    property var selectionMode: RegionSelection.SelectionMode.RectCorners
    property var phase: RegionSelection.Phase.Select
    property string saveTo: ""  // "folder" | "clipboard" from the capture toolbar, else ""
    property int delay: 0       // its timer (s)
    property bool voice: false  // record the microphone too
    signal dismiss()

    // Styles
    property string screenshotDir: Directories.screenshotTemp
    property color overlayColor: ColorUtils.transparentize(Appearance.m3colors.m3scrim, 0.4)
    property color brightText: Appearance.m3colors.darkmode ? Appearance.colors.colOnLayer0 : Appearance.colors.colLayer0
    property color brightSecondary: Appearance.m3colors.darkmode ? Appearance.colors.colSecondary : Appearance.colors.colOnSecondary
    property color brightTertiary: Appearance.m3colors.darkmode ? Appearance.colors.colTertiary : Qt.lighter(Appearance.colors.colPrimary)
    property color selectionBorderColor: ColorUtils.mix(brightText, brightSecondary, 0.5)
    property color windowBorderColor: brightSecondary
    property color windowFillColor: ColorUtils.transparentize(windowBorderColor, 0.85)
    property color imageBorderColor: brightTertiary
    property color imageFillColor: ColorUtils.transparentize(imageBorderColor, 0.85)
    property real targetRegionOpacity: Config.options.regionSelector.targetRegions.opacity
    property real contentRegionOpacity: Config.options.regionSelector.targetRegions.contentRegionOpacity

    // Vars for indicators
    // Hyprland lists them bottom to top; the first match must be the one in front
    // floating windows before others. Not with sort(): here it mixes what is equal once there are more than a few
    readonly property var windows: { const l = [...HyprlandData.windowList].reverse(); return [...l.filter(w => w.floating), ...l.filter(w => !w.floating)]; }
    readonly property var layers: HyprlandData.layers
    readonly property real falsePositivePreventionRatio: 0.5

    // Screen & interaction vars
    readonly property HyprlandMonitor hyprlandMonitor: Hyprland.monitorFor(screen)
    readonly property real monitorScale: hyprlandMonitor.scale
    readonly property real monitorOffsetX: hyprlandMonitor.x
    readonly property real monitorOffsetY: hyprlandMonitor.y
    property int activeWorkspaceId: hyprlandMonitor.activeWorkspace?.id ?? 0
    // shown on top of the desktop: the minimized windows (Super+Shift+H) and other special workspaces. 0 = none
    readonly property int specialWorkspaceId: HyprlandData.monitors.find(m => m.name === root.hyprlandMonitor?.name)?.specialWorkspace?.id ?? 0
    property string screenshotPath: `${root.screenshotDir}/image-${screen.name}`
    property real dragStartX: 0
    property real dragStartY: 0
    property real draggingX: 0
    property real draggingY: 0
    property real dragDiffX: 0
    property real dragDiffY: 0
    property bool draggedAway: (dragDiffX !== 0 || dragDiffY !== 0)
    property bool dragging: false
    property list<point> points: []
    property var mouseButton: null
    property var imageRegions: []
    property int barHeight: 0
    Process {
        running: true
        command: ["hyprctl", "getoption", "plugin:hyprbars:bar_height", "-j"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.barHeight = JSON.parse(text).int ?? 0; } catch (e) { root.barHeight = 0; } }
        }
    }
    // tags set by ~/.config/hypr/custom/termbar.lua on windows without the title bar (same test in capture.sh)
    function titleBarHeight(w) {
        const tags = Array.isArray(w.tags) ? w.tags : [];
        return w.fullscreen === 2 || tags.some(t => /^nx-(nobar|csd)\*?$/.test(t)) ? 0 : root.barHeight;
    }
    readonly property list<var> windowRegions: RegionFunctions.filterWindowRegionsByLayers(
        [...root.windows.filter(w => root.specialWorkspaceId !== 0 && w.workspace.id === root.specialWorkspaceId),
            ...root.windows.filter(w => w.workspace.id === root.activeWorkspaceId && w.workspace.id !== root.specialWorkspaceId)],
        root.layerRegions
    ).map(window => {
        // the compositor draws the title bar above the window's own area: it belongs to the picture
        const top = window.at[1] - root.monitorOffsetY;
        const bar = Math.max(0, Math.min(root.titleBarHeight(window), top));
        return {
            at: [window.at[0] - root.monitorOffsetX, top - bar],
            size: [window.size[0], window.size[1] + bar],
            class: window.class,
            title: window.title,
            square: window.fullscreen > 0, // maximized: no round corners
        }
    })
    readonly property list<var> layerRegions: {
        const layersOfThisMonitor = root.layers[root.hyprlandMonitor.name]
        const topLayers = layersOfThisMonitor?.levels["2"]
        if (!topLayers) return [];
        const nonBarTopLayers = topLayers
            .filter(layer => !RegionFunctions.isChrome(layer.namespace) && layer.w > 1 && layer.h > 1)
            .map(layer => {
            return {
                at: [layer.x, layer.y],
                size: [layer.w, layer.h],
                namespace: layer.namespace,
            }
        })
        const offsetAdjustedLayers = nonBarTopLayers.map(layer => {
            return {
                at: [layer.at[0] - root.monitorOffsetX, layer.at[1] - root.monitorOffsetY],
                size: layer.size,
                namespace: layer.namespace,
            }
        });
        return offsetAdjustedLayers;
    }

    // Config
    property bool isCircleSelection: (root.selectionMode === RegionSelection.SelectionMode.Circle)
    property bool enableWindowRegions: Config.options.regionSelector.targetRegions.windows && !isCircleSelection
    property bool enableLayerRegions: Config.options.regionSelector.targetRegions.layers && !isCircleSelection
    property bool enableContentRegions: Config.options.regionSelector.targetRegions.content

    // Target
    property real targetedRegionX: -1
    property real targetedRegionY: -1
    property real targetedRegionWidth: 0
    property real targetedRegionHeight: 0
    function targetedRegionValid() {
        return root.targetedRegionWidth > 0 && root.targetedRegionHeight > 0 // a window may start left of the screen
    }
    function setRegionToTargeted() {
        const padding = Config.options.regionSelector.targetRegions.selectionPadding; // room for the border, which is cut off otherwise
        root.regionX = root.targetedRegionX - padding;
        root.regionY = root.targetedRegionY - padding;
        root.regionWidth = root.targetedRegionWidth + padding * 2;
        root.regionHeight = root.targetedRegionHeight + padding * 2;
    }

    function updateTargetedRegion(x, y) {
        // Image regions
        const clickedRegion = root.imageRegions.find(region => {
            return region.at[0] <= x && x <= region.at[0] + region.size[0] && region.at[1] <= y && y <= region.at[1] + region.size[1];
        });
        if (clickedRegion) {
            root.targetedRegionX = clickedRegion.at[0];
            root.targetedRegionY = clickedRegion.at[1];
            root.targetedRegionWidth = clickedRegion.size[0];
            root.targetedRegionHeight = clickedRegion.size[1];
            return;
        }

        // Layer regions
        const clickedLayer = root.enableLayerRegions && root.layerRegions.find(region => {
            return region.at[0] <= x && x <= region.at[0] + region.size[0] && region.at[1] <= y && y <= region.at[1] + region.size[1];
        });
        if (clickedLayer) {
            root.targetedRegionX = clickedLayer.at[0];
            root.targetedRegionY = clickedLayer.at[1];
            root.targetedRegionWidth = clickedLayer.size[0];
            root.targetedRegionHeight = clickedLayer.size[1];
            return;
        }

        // Window regions
        const clickedWindow = root.enableWindowRegions && root.windowRegions.find(region => {
            return region.at[0] <= x && x <= region.at[0] + region.size[0] && region.at[1] <= y && y <= region.at[1] + region.size[1];
        });
        if (clickedWindow) {
            root.targetedRegionX = clickedWindow.at[0];
            root.targetedRegionY = clickedWindow.at[1];
            root.targetedRegionWidth = clickedWindow.size[0];
            root.targetedRegionHeight = clickedWindow.size[1];
            return;
        }

        root.targetedRegionX = -1;
        root.targetedRegionY = -1;
        root.targetedRegionWidth = 0;
        root.targetedRegionHeight = 0;
    }

    // a window that was only moved or resized tells nobody: ask where they are now
    Component.onCompleted: HyprlandData.markDirty({ clients: true }, 0)
    onWindowRegionsChanged: if (mouseArea.containsMouse && !root.dragging && root.phase === RegionSelection.Phase.Select) root.updateTargetedRegion(mouseArea.mouseX, mouseArea.mouseY)

    // set by the pointer, the W and F keys and the buttons. Not bindings: the first assignment would end them, and a
    // second selection would then not follow the pointer any more.
    property real regionWidth: 0
    property real regionHeight: 0
    property real regionX: 0
    property real regionY: 0
    function setRegion(x, y, w, h) { root.regionX = x; root.regionY = y; root.regionWidth = w; root.regionHeight = h; }

    // Screenshot
    TempScreenshotProcess {
        id: screenshotProc
        running: true
        screen: root.screen
        screenshotDir: root.screenshotDir
        screenshotPath: root.screenshotPath
        onExited: (exitCode, exitStatus) => {
            root.frozen = exitCode === 0;
            if (!root.frozen && !root.isRecording) { // the file still has the picture from last time
                Act.say(Translation.tr("Screenshot failed"), Translation.tr("The picture could not be written."));
                root.dismiss();
                return;
            }
            if (root.frozen && root.enableContentRegions) imageDetectionProcess.running = true;
            root.preparationDone = !checkRecordingProc.running;
        }
    }
    property bool isRecording: root.action === RegionSelection.SnipAction.Record || root.action === RegionSelection.SnipAction.RecordWithSound
    property bool frozen: false // there is a new picture of the screen
    property bool handedOver: false // a command works with the picture, and takes it away itself
    Component.onDestruction: if (!root.handedOver) Quickshell.execDetached(["rm", "-f", "--", root.screenshotPath]) // it shows the whole screen
    property bool recordingShouldStop: false
    Process {
        id: checkRecordingProc
        running: isRecording
        command: ["pidof", "wf-recorder"]
        onExited: (exitCode, exitStatus) => {
            root.recordingShouldStop = (exitCode === 0); // first: the next line acts on it
            root.preparationDone = !screenshotProc.running
        }
    }
    property bool preparationDone: false
    onPreparationDoneChanged: {
        if (!preparationDone) return;
        if (root.isRecording && root.recordingShouldStop) {
            Quickshell.execDetached([Directories.recordScriptPath]);
            root.dismiss();
            return;
        }
        root.visible = true;
    }

    Process {
        id: imageDetectionProcess
        command: ["bash", "-c", `${Directories.scriptPath}/images/find-regions-venv.sh ` 
            + `--hyprctl ` 
            + `--image '${StringUtils.shellSingleQuoteEscape(root.screenshotPath)}' ` 
            + `--max-width ${Math.round(root.screen.width * root.falsePositivePreventionRatio)} ` 
            + `--max-height ${Math.round(root.screen.height * root.falsePositivePreventionRatio)} `]
        stdout: StdioCollector {
            id: imageDimensionCollector
            onStreamFinished: {
                // a missing venv / OpenCV prints nothing or a traceback: no image regions, not a TypeError
                let found = [];
                try { found = JSON.parse(imageDimensionCollector.text); } catch (e) { found = []; }
                imageRegions = RegionFunctions.filterImageRegions(Array.isArray(found) ? found : [], root.windowRegions);
            }
        }
    }

    function getScreenshotAction() {
        switch(root.action) {
            case RegionSelection.SnipAction.Copy:
                return ScreenshotAction.Action.Copy;
            case RegionSelection.SnipAction.Edit:
                return ScreenshotAction.Action.Edit;
            case RegionSelection.SnipAction.Search:
                return ScreenshotAction.Action.Search;
            case RegionSelection.SnipAction.CharRecognition:
                return ScreenshotAction.Action.CharRecognition;
            case RegionSelection.SnipAction.Record:
                return ScreenshotAction.Action.Record;
            case RegionSelection.SnipAction.RecordWithSound:
                return ScreenshotAction.Action.RecordWithSound;
            default:
                console.warn("[Region Selector] Unknown snip action, skipping snip.");
                root.dismiss();
                return;
        }
    }

    // ---------------- NexusOS screenshot flow (Copy / Edit actions) ----------------
    // select (drag, click a window, or click empty space for the whole screen) -> review: rounded cut-out,
    // size pill, toolbar (Copy, Save, Edit, Window, Screen, timer) -> act. Other actions snip at once.
    readonly property bool isShot: root.action === RegionSelection.SnipAction.Copy || root.action === RegionSelection.SnipAction.Edit
    readonly property bool hasRegion: root.regionWidth > 2 && root.regionHeight > 2
    readonly property int pxW: Math.round(root.regionWidth * root.monitorScale)
    readonly property int pxH: Math.round(root.regionHeight * root.monitorScale)
    readonly property string primaryKind: root.saveTo === "folder" ? "save" : "copy" // Enter and the filled button
    // the toolbar's timer applies to whichever button is used
    function act(kind) { root.delay > 0 ? root.startTimer(kind) : root.shoot(kind, 0); }
    function clampRegion() {
        const x = Math.max(0, root.regionX), y = Math.max(0, root.regionY);
        root.setRegion(x, y, Math.max(0, Math.min(root.regionX + root.regionWidth, root.screen.width) - x),
            Math.max(0, Math.min(root.regionY + root.regionHeight, root.screen.height) - y));
    }
    // the keyboard alone (after GNOME Shell's screenshot.js): the arrows move the selection, with Shift they move its far corner, with Ctrl by one pixel
    function nudge(key, modifiers) {
        const step = modifiers & Qt.ControlModifier ? 1 : 10, W = root.screen.width, H = root.screen.height, lim = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
        const dx = (key === Qt.Key_Right) - (key === Qt.Key_Left), dy = (key === Qt.Key_Down) - (key === Qt.Key_Up);
        const x = root.regionX, y = root.regionY, w = root.regionWidth, h = root.regionHeight;
        if (modifiers & Qt.ShiftModifier) root.setRegion(x, y, lim(w + dx * step, 10, W - x), lim(h + dy * step, 10, H - y));
        else root.setRegion(lim(x + dx * step, 0, W - w), lim(y + dy * step, 0, H - h), w, h);
    }
    function selectMiddle() { root.setRegion(Math.round(root.screen.width / 4), Math.round(root.screen.height / 4), Math.round(root.screen.width / 2), Math.round(root.screen.height / 2)); }
    function selectScreen() { root.regionX = 0; root.regionY = 0; root.regionWidth = root.screen.width; root.regionHeight = root.screen.height; }
    function selectWindow() {
        // the window under the middle of the selection (or under the pointer)
        const cx = root.hasRegion ? root.regionX + root.regionWidth / 2 : mouseArea.mouseX;
        const cy = root.hasRegion ? root.regionY + root.regionHeight / 2 : mouseArea.mouseY;
        const w = root.windowRegions.find(r => r.at[0] <= cx && cx <= r.at[0] + r.size[0] && r.at[1] <= cy && cy <= r.at[1] + r.size[1]);
        if (!w) return;
        root.regionX = w.at[0]; root.regionY = w.at[1]; root.regionWidth = w.size[0]; root.regionHeight = w.size[1];
        root.clampRegion();
    }
    // "X,Y WxH" for grim and wf-recorder, which records the whole screen when the area reaches one point past its edge
    function layoutArea() {
        const l = Math.round(root.regionX), t = Math.round(root.regionY);
        const w = Math.min(Math.round(root.regionX + root.regionWidth), Math.floor(root.screen.width)) - l, h = Math.min(Math.round(root.regionY + root.regionHeight), Math.floor(root.screen.height)) - t;
        return `${root.monitorOffsetX + l},${root.monitorOffsetY + t} ${w}x${h}`;
    }
    function q(p) { return "'" + StringUtils.shellSingleQuoteEscape(p) + "'"; }
    // kind: "copy" | "save" | "edit"; wait: seconds until the live screen is captured, 0 = crop the frozen frame now
    function shoot(kind, wait) {
        const fresh = wait > 0;
        const ts = Qt.formatDateTime(new Date(Date.now() + wait * 1000), "yyyy-MM-dd_HH.mm.ss");
        const ownDir = FileUtils.expandHome(Config.options.screenSnip.savePath);
        const saveDir = ownDir !== "" ? root.q(ownDir) : kind === "save" ? '"$(xdg-user-dir PICTURES)/Screenshots"' : ""; // quoted for bash
        const outQ = saveDir !== "" ? `${saveDir}/Screenshot_${ts}.png` : root.q(`${root.screenshotDir}/shot-${ts}.png`);
        const grab = fresh
            ? `grim -g ${root.q(root.layoutArea())} ${outQ}`
            : `magick ${root.q(root.screenshotPath)} -crop ${root.pxW}x${root.pxH}+${Math.round(root.regionX * root.monitorScale)}+${Math.round(root.regionY * root.monitorScale)} +repage ${outQ}`;
        const title = kind === "save" ? Translation.tr("Screenshot saved") : Translation.tr("Screenshot copied");
        const sub = `${root.pxW} × ${root.pxH}` + (saveDir !== "" ? "  ·  " + (ownDir || Translation.tr("Pictures/Screenshots")) : "");
        const editor = Config.options.regionSelector.annotation.useSatty ? "satty" : "swappy";
        // without a folder the pictures lie in memory: the last 5 stay, for their notifications
        const tidy = saveDir !== "" ? "" : `ls -1t ${root.q(root.screenshotDir)}/shot-*.png | tail -n +6 | xargs -r -d '\\n' rm -f; `;
        const then = kind === "edit"
            ? `if command -v ${editor} >/dev/null; then ${editor} -f ${outQ}; else "$HOME/.local/bin/nexus-do" --say ${root.q(Translation.tr("Couldn't edit the screenshot"))} ${root.q(Translation.tr("%1 isn't installed.").arg(editor))}; fi`
            // image + file hint -> a popup card with the thumbnail and Open / Edit / Show in Files / Delete (Notifications.nexusActions)
            : `t=${root.q(title)}; wl-copy < ${outQ} || ${kind === "save" ? "true" : `t=${root.q(Translation.tr("The screenshot was not copied"))}`}; notify-send -a ${root.q(Translation.tr("Screenshot"))} -i ${outQ} -h string:image-path:${outQ} -h string:x-nexus-file:${outQ} "$t" ${root.q(sub)}`;
        root.handedOver = !fresh;
        CaptureFlow.start(wait, root.screen.name, ["bash", "-c", `if mkdir -p "$(dirname ${outQ})" && ${grab}; then rm -f ${root.q(root.screenshotPath)}; ${tidy}${then}; `
            + `else notify-send -a ${root.q(Translation.tr("Screenshot"))} ${root.q(Translation.tr("Screenshot failed"))} ${root.q(Translation.tr("The picture could not be written."))}; fi`]);
        root.dismiss();
    }
    function startTimer(kind) { root.shoot(kind, root.delay > 0 ? root.delay : 3); }

    // Execution after selection
    function snip() {
        // Validity check
        if (root.regionWidth <= 0 || root.regionHeight <= 0) {
            root.dismiss(); // a plain click on nothing
            return;
        }

        root.clampRegion();

        // Adjust action
        if (root.action === RegionSelection.SnipAction.Copy || root.action === RegionSelection.SnipAction.Edit) {
            root.action = root.mouseButton === Qt.RightButton ? RegionSelection.SnipAction.Edit : RegionSelection.SnipAction.Copy;
        }
        
        const screenshotDir = FileUtils.expandHome(Config.options.screenSnip.savePath);
        var screenshotAction = root.getScreenshotAction();
        const command = ScreenshotAction.getCommand(
            root.regionX * root.monitorScale, //
            root.regionY * root.monitorScale, //
            root.regionWidth * root.monitorScale,// 
            root.regionHeight * root.monitorScale, //
            root.screenshotPath, //
            screenshotAction, //
            screenshotDir
        )
        if (root.isRecording) {
            // wf-recorder takes layout coordinates, not this screen's pixels
            const rec = [Directories.recordScriptPath, "--region", root.layoutArea()];
            if (root.action === RegionSelection.SnipAction.RecordWithSound) rec.push("--sound");
            if (root.voice) rec.push("--voice");
            CaptureFlow.start(root.delay, root.screen.name, rec);
            if (root.delay > 0) { root.dismiss(); return; }
            root.phase = RegionSelection.Phase.Post
            root.selectionMode = RegionSelection.SelectionMode.RectCorners
        } else {
            root.handedOver = true;
            Quickshell.execDetached(command);
            root.dismiss();
        }
    }
    // the border around a recorded area goes away when the recording ends (record.sh empties its state file)
    property bool recordingSeen: false
    Timer { // a recording that failed at once
        interval: 3000
        running: root.phase === RegionSelection.Phase.Post
        onTriggered: if (!root.recordingSeen) root.dismiss()
    }
    FileView {
        path: root.phase === RegionSelection.Phase.Post ? `${Quickshell.env("XDG_RUNTIME_DIR")}/nexus-recording` : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            if (text().trim().length > 0) root.recordingSeen = true;
            else if (root.recordingSeen) root.dismiss();
        }
    }

    // Only clickable in Selection phase
    mask: Region {
        item: switch(root.phase) {
            case RegionSelection.Phase.Select: return mouseArea;
            case RegionSelection.Phase.Review: return mouseArea;
            case RegionSelection.Phase.Post: return null;
        }
    }

    Image { // For freezing: the grim capture (physical pixels) scaled to the output
        anchors.fill: parent
        source: root.preparationDone && root.frozen && root.phase !== RegionSelection.Phase.Post ? "file://" + root.screenshotPath : ""
        cache: false
        smooth: true
        visible: root.phase === RegionSelection.Phase.Select || root.phase === RegionSelection.Phase.Review

        focus: root.visible
        Keys.onPressed: (event) => { // Esc to close
            if (event.key === Qt.Key_Escape) {
                root.dismiss();
            } else if (root.phase === RegionSelection.Phase.Select && root.isShot && !root.dragging) {
                if ([Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down, Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) root.selectMiddle();
                else if (event.key === Qt.Key_W) root.selectWindow();
                else if (event.key === Qt.Key_F) root.selectScreen();
                if (root.hasRegion) root.phase = RegionSelection.Phase.Review;
            } else if (root.phase === RegionSelection.Phase.Review) {
                if ([Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].includes(event.key)) root.nudge(event.key, event.modifiers);
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.act(root.primaryKind);
                else if (event.key === Qt.Key_C && (event.modifiers & Qt.ControlModifier)) root.act("copy");
                else if (event.key === Qt.Key_S && (event.modifiers & Qt.ControlModifier)) root.act("save");
                else if (event.key === Qt.Key_E) root.act("edit");
                else if (event.key === Qt.Key_W) root.selectWindow();
                else if (event.key === Qt.Key_F) root.selectScreen();
                else if (event.key === Qt.Key_T) root.startTimer(root.primaryKind);
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true

        // Controls. In the review the finished selection can be moved (inside) and resized (edges, corners), as in the
        // screenshot tools of macOS, GNOME and KDE; anywhere else starts a new one. A right click while dragging gives up.
        readonly property int slip: 5 // px a hand may slip in a click
        property string part: ""      // what is dragged: "" new selection, "in" the whole, or edges: any of n s e w
        property var before: null     // the selection as it was, for giving up
        property bool moved: false
        function partAt(x, y) {
            if (root.phase !== RegionSelection.Phase.Review || !root.isShot || !root.hasRegion) return "";
            const l = root.regionX, t = root.regionY, w = root.regionWidth, h = root.regionHeight, m = 10;
            if (x < l - m || x > l + w + m || y < t - m || y > t + h + m) return "";
            const ix = Math.min(m, w / 4), iy = Math.min(m, h / 4);
            return ((y < t + iy ? "n" : y > t + h - iy ? "s" : "") + (x < l + ix ? "w" : x > l + w - ix ? "e" : "")) || "in";
        }
        readonly property string over: root.dragging ? part : containsMouse ? partAt(mouseX, mouseY) : ""
        cursorShape: ({ "in": root.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor, n: Qt.SizeVerCursor, s: Qt.SizeVerCursor, e: Qt.SizeHorCursor, w: Qt.SizeHorCursor,
            nw: Qt.SizeFDiagCursor, se: Qt.SizeFDiagCursor, ne: Qt.SizeBDiagCursor, sw: Qt.SizeBDiagCursor })[over] ?? Qt.CrossCursor
        function giveUp() {
            if (!root.dragging) return;
            root.dragging = false;
            root.points = [];
            root.dragDiffX = root.dragDiffY = 0; // the windows light up again under the pointer
            const r = before;
            root.setRegion(r.x, r.y, r.w, r.h);
            if (r.review) root.phase = RegionSelection.Phase.Review;
        }
        onCanceled: giveUp()
        onPressed: (mouse) => {
            if (pressedButtons !== mouse.button) { giveUp(); return; }
            before = { x: root.regionX, y: root.regionY, w: root.regionWidth, h: root.regionHeight, review: root.phase === RegionSelection.Phase.Review };
            part = partAt(mouse.x, mouse.y);
            moved = false;
            root.points = [];
            root.dragStartX = mouse.x;
            root.dragStartY = mouse.y;
            root.draggingX = mouse.x;
            root.draggingY = mouse.y;
            root.dragging = true;
            root.mouseButton = mouse.button;
        }
        onReleased: (mouse) => {
            if (!root.dragging || mouse.button !== root.mouseButton) return;
            if (!moved) {
                if (part !== "") { root.dragging = false; return; } // a click on the finished selection keeps it
                root.setRegion(0, 0, 0, 0);
                root.updateTargetedRegion(mouse.x, mouse.y); // the pointer may not have moved since the picker opened
                if (root.targetedRegionValid()) root.setRegionToTargeted();
                else if (root.isShot) root.selectScreen(); // a click on empty space: the whole screen
            }
            // Circle selection
            else if (root.selectionMode === RegionSelection.SelectionMode.Circle) {
                const padding = Config.options.regionSelector.circle.padding + Config.options.regionSelector.circle.strokeWidth / 2;
                const dragPoints = (root.points.length > 0) ? root.points : [{ x: mouseArea.mouseX, y: mouseArea.mouseY }];
                const maxX = Math.max(...dragPoints.map(p => p.x));
                const minX = Math.min(...dragPoints.map(p => p.x));
                const maxY = Math.max(...dragPoints.map(p => p.y));
                const minY = Math.min(...dragPoints.map(p => p.y));
                root.setRegion(minX - padding, minY - padding, maxX - minX + padding * 2, maxY - minY + padding * 2);
            }
            root.dragging = false;
            if (root.isShot) {
                root.clampRegion();
                root.phase = RegionSelection.Phase.Review;
                return;
            }
            root.snip();
        }
        onEntered: root.updateTargetedRegion(mouseX, mouseY)
        onPositionChanged: (mouse) => {
            root.updateTargetedRegion(mouse.x, mouse.y);
            if (!root.dragging) return;
            const dx = mouse.x - root.dragStartX, dy = mouse.y - root.dragStartY;
            if (!moved && Math.hypot(dx, dy) <= slip) return;
            if (!moved) { moved = true; if (part === "") root.phase = RegionSelection.Phase.Select; }
            root.draggingX = mouse.x;
            root.draggingY = mouse.y;
            root.dragDiffX = dx;
            root.dragDiffY = dy;
            root.points.push({ x: mouse.x, y: mouse.y });
            const b = before, W = root.screen.width, H = root.screen.height, lim = (v, hi) => Math.max(0, Math.min(hi, v));
            if (part === "") root.setRegion(Math.min(root.dragStartX, mouse.x), Math.min(root.dragStartY, mouse.y), Math.abs(dx), Math.abs(dy));
            else if (part === "in") root.setRegion(lim(b.x + dx, W - b.w), lim(b.y + dy, H - b.h), b.w, b.h);
            else { // an edge pulled past the opposite one turns the selection over
                const x1 = lim(b.x + (part.includes("w") ? dx : 0), W), x2 = lim(b.x + b.w + (part.includes("e") ? dx : 0), W);
                const y1 = lim(b.y + (part.includes("n") ? dy : 0), H), y2 = lim(b.y + b.h + (part.includes("s") ? dy : 0), H);
                root.setRegion(Math.min(x1, x2), Math.min(y1, y2), Math.abs(x2 - x1), Math.abs(y2 - y1));
            }
        }

        Loader {
            z: 2
            anchors.fill: parent
            active: root.selectionMode === RegionSelection.SelectionMode.RectCorners && !root.isShot
            sourceComponent: RectCornersSelectionDetails {
                regionX: root.regionX
                regionY: root.regionY
                regionWidth: root.regionWidth
                regionHeight: root.regionHeight
                mouseX: mouseArea.mouseX
                mouseY: mouseArea.mouseY
                color: root.selectionBorderColor
                overlayColor: root.overlayColor
                breathingBorderOnly: root.phase === RegionSelection.Phase.Post
            }
        }

        Loader {
            z: 2
            anchors.fill: parent
            active: root.selectionMode === RegionSelection.SelectionMode.Circle
            sourceComponent: CircleSelectionDetails {
                color: root.selectionBorderColor
                overlayColor: root.overlayColor
                points: root.points
            }
        }

        // Label with an icon at the bottom right
        CursorGuide {
            z: 9999
            visible: root.phase === RegionSelection.Phase.Select && !(root.isShot && root.dragging)
            x: root.dragging ? root.regionX + root.regionWidth : mouseArea.mouseX
            y: root.dragging ? root.regionY + root.regionHeight : mouseArea.mouseY
            action: root.action
            selectionMode: root.selectionMode
        }

        // Window regions
        Repeater {
            model: ScriptModel {
                values: {
                    if (root.phase === RegionSelection.Phase.Select && root.enableWindowRegions) {
                        return root.windowRegions
                    } else {
                        return []
                    }
                }
            }
            delegate: TargetRegion {
                z: 2
                required property var modelData
                clientDimensions: modelData
                showIcon: true
                targeted: !root.draggedAway && //
                    (root.targetedRegionX === modelData.at[0]  //
                    && root.targetedRegionY === modelData.at[1] //
                    && root.targetedRegionWidth === modelData.size[0] //
                    && root.targetedRegionHeight === modelData.size[1])

                opacity: root.draggedAway ? 0 : root.targetRegionOpacity
                borderColor: root.windowBorderColor
                fillColor: targeted ? root.windowFillColor : "transparent"
                text: `${modelData.class}`
                radius: modelData.square ? 0 : Appearance.rounding.windowRounding
            }
        }

        // Layer regions
        Repeater {
            model: ScriptModel {
                values: {
                    if (root.phase === RegionSelection.Phase.Select && root.enableLayerRegions) {
                        return root.layerRegions
                    } else {
                        return []
                    }
                }
            }
            delegate: TargetRegion {
                z: 3
                required property var modelData
                clientDimensions: modelData
                targeted: !root.draggedAway &&
                    (root.targetedRegionX === modelData.at[0] 
                    && root.targetedRegionY === modelData.at[1]
                    && root.targetedRegionWidth === modelData.size[0]
                    && root.targetedRegionHeight === modelData.size[1])

                opacity: root.draggedAway ? 0 : root.targetRegionOpacity
                borderColor: root.windowBorderColor
                fillColor: targeted ? root.windowFillColor : "transparent"
                text: `${modelData.namespace}`
                radius: Appearance.rounding.windowRounding
            }
        }

        // Content regions
        Repeater {
            model: ScriptModel {
                values: {
                    if (root.phase === RegionSelection.Phase.Select && root.enableContentRegions) {
                        return root.imageRegions
                    } else {
                        return []
                    }
                }
            }
            delegate: TargetRegion {
                z: 4
                required property var modelData
                clientDimensions: modelData
                targeted: !root.draggedAway &&
                    (root.targetedRegionX === modelData.at[0] 
                    && root.targetedRegionY === modelData.at[1]
                    && root.targetedRegionWidth === modelData.size[0]
                    && root.targetedRegionHeight === modelData.size[1])

                opacity: root.draggedAway ? 0 : root.contentRegionOpacity
                borderColor: root.imageBorderColor
                fillColor: targeted ? root.imageFillColor : "transparent"
                text: Translation.tr("Content region")
            }
        }

        // Controls
        Row {
            id: regionSelectionControls
            z: 10
            visible: root.phase === RegionSelection.Phase.Select && !root.isShot
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: -height
            }
            opacity: 0
            Connections {
                target: root
                function onVisibleChanged() {
                    if (!visible) return;
                    regionSelectionControls.anchors.bottomMargin = 8;
                    regionSelectionControls.opacity = 1;
                }
            }
            Behavior on opacity {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }
            Behavior on anchors.bottomMargin {
                animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
            }
            spacing: Appearance.spacing.s

            OptionsToolbar {
                Synchronizer on action {
                    property alias source: root.action
                }
                Synchronizer on selectionMode {
                    property alias source: root.selectionMode
                }
                onDismiss: root.dismiss();
            }
            ToolbarPairedFab {
                anchors.verticalCenter: parent.verticalCenter
                iconText: "close"
                onClicked: root.dismiss();
                StyledToolTip {
                    text: Translation.tr("Close")
                }
            }
        }

        // ---------------- NexusOS screenshot visuals (Copy / Edit) ----------------
        // dim scrim with the selection cut out (rounded 12 px, one even-odd path)
        Shape {
            id: shotScrim
            z: 1
            anchors.fill: parent
            visible: root.isShot && (root.phase === RegionSelection.Phase.Select || root.phase === RegionSelection.Phase.Review)
            preferredRendererType: Shape.CurveRenderer
            readonly property bool cut: root.hasRegion && (root.dragging || root.phase === RegionSelection.Phase.Review)
            readonly property real r: Math.min(12, root.regionWidth / 2, root.regionHeight / 2)
            ShapePath {
                fillColor: ColorUtils.transparentize(Appearance.m3colors.m3scrim, 0.55)   // 45 % theme scrim outside
                strokeWidth: -1
                fillRule: ShapePath.OddEvenFill
                PathSvg {
                    path: {
                        const W = shotScrim.width, H = shotScrim.height;
                        let p = `M 0 0 L ${W} 0 L ${W} ${H} L 0 ${H} Z`;
                        if (!shotScrim.cut) return p;
                        const x = root.regionX, y = root.regionY, w = root.regionWidth, h = root.regionHeight, r = shotScrim.r;
                        return p + ` M ${x + r} ${y} L ${x + w - r} ${y} A ${r} ${r} 0 0 1 ${x + w} ${y + r}`
                            + ` L ${x + w} ${y + h - r} A ${r} ${r} 0 0 1 ${x + w - r} ${y + h}`
                            + ` L ${x + r} ${y + h} A ${r} ${r} 0 0 1 ${x} ${y + h - r}`
                            + ` L ${x} ${y + r} A ${r} ${r} 0 0 1 ${x + r} ${y} Z`;
                    }
                }
            }
        }
        // selection ring
        Rectangle {
            z: 2
            visible: shotScrim.visible && shotScrim.cut
            // 2 px ring entirely outside the cut-out (the selection itself stays clear)
            x: root.regionX - 2; y: root.regionY - 2
            width: root.regionWidth + 4; height: root.regionHeight + 4
            radius: shotScrim.r + 2
            color: "transparent"
            border.width: 2
            border.color: Appearance.colors.colPrimary
        }
        // size readout pill (real pixels), above the selection (inside when there is no room)
        Rectangle {
            id: sizePill
            z: 3
            visible: shotScrim.visible && shotScrim.cut
            readonly property bool above: root.regionY > height + 12
            x: Math.max(8, Math.min(root.regionX, parent.width - width - 8))
            y: above ? root.regionY - height - 8 : root.regionY + 8
            width: sizeText.implicitWidth + 20
            height: 28
            radius: Appearance.rounding.verysmall
            color: Appearance.m3colors.m3surfaceContainerHigh
            StyledText {
                id: sizeText
                anchors.centerIn: parent
                text: `${root.pxW} × ${root.pxH}`
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.Medium
                color: Appearance.m3colors.m3onSurface
            }
        }
        // hint before the first drag
        Rectangle {
            z: 3
            visible: root.phase === RegionSelection.Phase.Select && !root.dragging
            anchors.horizontalCenter: parent.horizontalCenter
            y: 76
            width: hintText.implicitWidth + 28
            height: Appearance.sizes.fieldHeight
            radius: Appearance.rounding.verysmall
            color: Appearance.m3colors.m3surfaceContainerHigh
            StyledText {
                id: hintText
                anchors.centerIn: parent
                // each part only while it is true: circling has no windows to click, and a setting can turn them off
                readonly property bool circle: root.selectionMode === RegionSelection.SelectionMode.Circle
                readonly property string purpose: root.isShot ? (circle ? Translation.tr("Draw around what you want") : Translation.tr("Drag to select"))
                    : root.action === RegionSelection.SnipAction.RecordWithSound ? (circle ? Translation.tr("Draw around the area to record, with sound") : Translation.tr("Drag over the area to record, with sound"))
                    : root.action === RegionSelection.SnipAction.Record ? (circle ? Translation.tr("Draw around the area to record") : Translation.tr("Drag over the area to record"))
                    : root.action === RegionSelection.SnipAction.CharRecognition ? (circle ? Translation.tr("Draw around text or a QR code to copy it") : Translation.tr("Drag over text or a QR code to copy it"))
                    : circle ? Translation.tr("Draw around a picture to look it up with Google Lens") : Translation.tr("Drag over a picture to look it up with Google Lens")
                text: [purpose, root.enableWindowRegions ? Translation.tr("click a window") : "",
                    root.isShot ? (root.enableWindowRegions ? Translation.tr("click anywhere else for the whole screen") : Translation.tr("click for the whole screen")) : "",
                    root.isShot ? Translation.tr("or use the arrow keys") : "", Translation.tr("Esc cancels")].filter(t => t !== "").join("  ·  ")
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.m3colors.m3onSurface
            }
        }

        // toolbar pill under the selection: Copy, Save, Edit | Window, Screen | Timer
        Rectangle {
            id: shotBar
            z: 20
            visible: root.isShot && root.phase === RegionSelection.Phase.Review && !root.dragging
            readonly property real below: root.regionY + root.regionHeight + 14
            readonly property bool fitsBelow: below + height + 12 < parent.height
            readonly property bool fitsAbove: root.regionY - height - 54 > 0
            x: Math.max(12, Math.min(root.regionX + root.regionWidth / 2 - width / 2, parent.width - width - 12))
            y: fitsBelow ? below : fitsAbove ? root.regionY - height - 50 : root.regionY + root.regionHeight - height - 14
            width: barRow.implicitWidth + 16
            height: 52
            radius: Appearance.rounding.card
            color: Appearance.m3colors.m3surfaceContainerHigh
            border.width: 1
            border.color: Appearance.colors.colCardBorder
            // grows in from 90 %
            property real pop: 0
            onVisibleChanged: pop = visible ? 1 : 0
            scale: 0.9 + 0.1 * pop
            opacity: pop
            Behavior on pop { enabled: !Appearance.reduceMotion; Anim { type: Anim.EmphasizedDecel; baseDuration: 200 } } 
            Row {
                id: barRow
                anchors.centerIn: parent
                spacing: Appearance.spacing.xs
                Repeater {
                    model: [
                        { id: "copy", icon: "content_copy", label: Translation.tr("Copy"), tip: root.primaryKind === "copy" ? "Enter" : "Ctrl C" },
                        { id: "save", icon: "save", label: Translation.tr("Save"), tip: root.primaryKind === "save" ? "Enter" : "Ctrl S" },
                        { id: "edit", icon: "edit", label: Translation.tr("Edit"), tip: "E" },
                        { id: "|" },
                        { id: "window", icon: "select_window", label: Translation.tr("Window"), tip: "W" },
                        { id: "screen", icon: "fullscreen", label: Translation.tr("Screen"), tip: "F" },
                        { id: "|" },
                        { id: "timer", icon: "timer", label: root.delay > 0 ? Translation.tr("%1 s").arg(root.delay) : Translation.tr("3 s"), tip: "T" },
                    ]
                    delegate: Item {
                        id: btn
                        required property var modelData
                        required property int index
                        readonly property bool sep: modelData.id === "|"
                        readonly property bool primary: modelData.id === root.primaryKind
                        width: sep ? 9 : btnRow.implicitWidth + 24
                        height: 40
                        anchors.verticalCenter: parent.verticalCenter
                        Accessible.role: btn.sep ? Accessible.Separator : Accessible.Button
                        Accessible.name: btn.modelData.label ?? ""
                        Accessible.onPressAction: btn.press()
                        function press() {
                            const id = btn.modelData.id;
                            if (id === "copy" || id === "save" || id === "edit") root.act(id);
                            else if (id === "window") root.selectWindow();
                            else if (id === "screen") root.selectScreen();
                            else if (id === "timer") root.startTimer(root.primaryKind);
                        }
                        Rectangle {
                            visible: btn.sep
                            anchors.centerIn: parent
                            width: 1; height: 22
                            color: Appearance.colors.colOutlineVariant
                        }
                        Rectangle {
                            visible: !btn.sep
                            anchors.fill: parent
                            radius: Appearance.rounding.verysmall
                            color: btnMouse.pressed && btnMouse.containsMouse ? (btn.primary ? Appearance.colors.colPrimaryActive : Appearance.colors.colSecondaryContainerActive)
                                : btn.primary ? (btnMouse.containsMouse ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary)
                                               : (btnMouse.containsMouse ? Appearance.colors.colSecondaryContainer : "transparent")
                            Behavior on color { CAnim { baseDuration: Appearance.animation.motion.fastEffects } }
                        }
                        Row {
                            id: btnRow
                            visible: !btn.sep
                            anchors.centerIn: parent
                            spacing: Appearance.spacing.s
                            MaterialSymbol {
                                anchors.verticalCenter: parent.verticalCenter
                                text: btn.modelData.icon ?? ""
                                iconSize: 19
                                color: btn.primary ? Appearance.colors.colOnPrimary : Appearance.m3colors.m3onSurface
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                text: btn.modelData.label ?? ""
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                font.weight: Font.Medium
                                color: btn.primary ? Appearance.colors.colOnPrimary : Appearance.m3colors.m3onSurface
                            }
                        }
                        MouseArea {
                            id: btnMouse
                            anchors.fill: parent
                            enabled: !btn.sep
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: btn.press()
                        }
                        StyledToolTip {
                            visible: btnMouse.containsMouse && !btn.sep
                            text: btn.modelData.tip ?? ""
                        }
                    }
                }
            }
        }
    }
}
