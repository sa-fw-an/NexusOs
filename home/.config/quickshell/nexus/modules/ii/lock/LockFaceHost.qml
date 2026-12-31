import QtQuick
import qs
import qs.services
import qs.services.media
import qs.modules.common

/**
 * Draws the lock face of the current desktop setup over the shared lock surface, and takes it away again when it does not
 * work: not there, does not compile, is not an Item, comes too late, or leaves nothing to see. Then `status` is "none" and
 * LockSurface shows its own. The password field stays in LockSurface in any case and always has the keys.
 */
Item {
    id: root
    required property var ui     // LockSurface
    required property var glance // LockGlance: weather, notifications, who is connected
    property string prompt: ""
    property bool alarm: false
    property bool wrong: false
    property bool lockedOut: false
    property string action: ""
    property bool powerFocus: false
    readonly property alias given: given
    signal submit()
    signal openPower()

    // chosen when this screen is locked. A setup that is applied meanwhile brings its face the next time
    property string file: Config.options.lock.face === "standard" ? "" : Setups.lockFace
    property string status: root.file !== "" ? "wait" : "none" // wait | up | none
    property rect powerBox: Qt.rect(0, 0, 0, 0)

    readonly property bool shown: root.status === "up"
    enabled: root.shown
    opacity: root.shown ? 1 : 0 // not `visible`: a Canvas that is made while hidden stays empty

    function drop(why: string): void {
        if (root.status === "none") return;
        console.warn(`[LockFace] ${root.file}: ${why}. The standard lock screen is shown.`);
        root.status = "none";
        Qt.callLater(() => { loader.active = false; });
    }
    function settle(): void {
        if (root.status !== "wait" || loader.status === Loader.Loading) return;
        if (loader.item instanceof Item && loader.item.lock === given && loader.item.field instanceof Item && loader.item.clock instanceof Item) root.status = "up";
        else root.drop(loader.status === Loader.Error ? "does not load" : "is not a lock face");
    }
    Component.onCompleted: {
        root.file = root.file;
        root.status = root.status;
        if (root.status === "wait") loader.setSource(root.file, { lock: given });
    }
    Timer { interval: 700; running: root.status === "wait"; onTriggered: root.drop("takes too long") }

    // Loaded, but is there something to see? A binding that fails leaves an item without a size or without a place.
    function seen(item: var): bool {
        let shown = 1;
        for (let i = item; i && i !== root; i = i.parent) { if (!i.visible) return false; shown *= i.opacity; }
        const at = item.mapToItem(root, item.width / 2, item.height / 2);
        return shown > 0.4 && item.width >= 16 && item.height >= 8 && at.x > 0 && at.y > 0 && at.x < root.width && at.y < root.height;
    }
    readonly property string look: `${given.resting} ${given.here} ${width} ${height}`
    onLookChanged: if (sight.running) sight.restart(); else sight.start()
    Timer {
        id: sight
        interval: 1000
        running: root.status === "up" && given.enter >= 1
        onTriggered: {
            if (root.status !== "up" || given.leaving || given.enter < 1 || root.width < 64) return;
            const f = loader.item;
            if (!f || !root.seen(given.here && !given.resting ? f.field : f.clock)) root.drop("nothing to see");
        }
    }

    // A Canvas (MaterialShape) that was made before the window was on the screen stays empty until it is asked again.
    function repaint(item: var): void {
        if (item instanceof Canvas) item.requestPaint();
        for (const child of item.children) root.repaint(child);
    }
    readonly property int stage: !root.shown || given.enter <= 0 ? 0 : given.enter < 1 ? 1 : 2
    onStageChanged: if (stage > 0 && loader.item) root.repaint(loader.item)

    // where the power menu opens
    function locate(): void {
        const p = loader.item?.power ?? null;
        root.powerBox = p instanceof Item ? p.mapToItem(root, 0, 0, p.width, p.height) : Qt.rect(root.width - 48, root.height - 48, 0, 0);
    }

    MouseArea { // the pointer is the lock screen's: nothing under the face can be reached
        anchors.fill: parent
        hoverEnabled: true
        onPressed: root.ui.pointerHere(true)
    }
    HoverHandler { // a scene that is drawn again reports the pointer without a move
        property point last: Qt.point(-1, -1)
        onPointChanged: {
            const at = point.position, from = last;
            last = Qt.point(at.x, at.y);
            if (from.x >= 0 && Math.abs(from.x - at.x) + Math.abs(from.y - at.y) > 2) root.ui.pointerHere(false);
        }
    }
    Loader {
        id: loader
        anchors.fill: parent
        asynchronous: true
        onStatusChanged: root.settle()
        onActiveFocusChanged: if (activeFocus) root.ui.forceFieldFocus() // the keys are the password field's
    }

    readonly property var player: MprisController.activePlayer
    readonly property bool followed: root.shown && !given.still && given.media !== null && (loader.item?.followsSong ?? false)
    Timer { interval: 1000; repeat: true; triggeredOnStart: true; running: root.followed && MediaIsland.playing; onTriggered: root.player?.positionChanged() }
    property bool counted: false // MediaIsland fetches covers from the web while somebody shows them
    function count(on: bool): void {
        if (on === root.counted) return;
        root.counted = on;
        MediaIsland.viewers += on ? 1 : -1;
    }
    readonly property bool wantsArt: root.shown && given.media !== null && !root.ui.fakeMedia
    onWantsArtChanged: root.count(root.wantsArt)
    Component.onDestruction: root.count(false)

    LockState {
        id: given
        here: root.ui.interactive
        resting: root.ui.resting && length === 0 && !busy && message === "" && !powerOpen
        still: root.ui.calm || !HyprlandData.screensOn || Appearance.reduceMotion
        enter: root.ui.enterT
        leave: root.ui.exitT
        rise: k => root.ui.enterOf(k)
        fall: k => root.ui.exitOf(k)
        now: DateTime.now
        time: DateTime.time
        clock: Config.options.time.format
        user: SystemInfo.username
        length: root.ui.textLength
        busy: root.ui.busy || (root.ui.preview && root.ui.previewState === "busy")
        wrong: root.wrong
        lockedOut: root.lockedOut
        prompt: root.prompt
        message: length > 0 ? (capsLock ? Translation.tr("Caps Lock is on") : "") : prompt === Translation.tr("Enter password") ? "" : prompt
        alarm: root.alarm
        action: root.action
        finger: !root.ui.fingerShown ? "" : root.ui.fingerNoticeIsError ? "failed" : root.ui.fpState
        capsLock: root.ui.capsOn
        layout: HyprlandXkb.currentLayoutCode.split(":").map(l => l.split("-")[0].slice(0, 4).toUpperCase()).join(" ")
        battery: (Config.options.lock.widgets?.battery ?? true) && (Battery.available || root.ui.fakeCharging) ? {
            percent: root.ui.fakeCharging ? 76 : Math.round(Battery.percentage * 100), charging: root.ui.fakeCharging || Battery.isCharging,
            plugged: Battery.onAc, low: Battery.isLow && !Battery.onAc && !root.ui.fakeCharging } : null
        weather: (Config.options.lock.widgets?.weather ?? true) ? root.glance?.weather ?? null : null
        notifications: (Config.options.lock.widgets?.notifications ?? true) ? root.glance?.notifCount ?? 0 : -1
        notices: notifications > 0 && (Config.options.lock.widgets?.notificationContent ?? false)
            ? (root.glance?.notifs ?? []).map(n => ({ app: n?.appName || Translation.tr("Notification"), text: n?.summary ?? "" })) : []
        remote: (Config.options.lock.widgets?.remoteSessions ?? true) ? root.glance?.remoteText ?? "" : ""
        media: !root.ui.showMedia ? null : root.ui.fakeMedia ? Object.assign({ art: "", canPrevious: true, canNext: true }, root.ui.fakeMedia)
            : MediaIsland.hasMedia ? { title: MediaIsland.mediaTitle, artist: MediaIsland.mediaArtist, art: MediaIsland.artSource, playing: MediaIsland.playing,
                canPrevious: root.player?.canGoPrevious ?? false, canNext: root.player?.canGoNext ?? false } : null
        songLength: root.followed ? MprisController.lengthOf(root.player) : 0
        songPosition: root.followed ? root.player?.position ?? 0 : 0
        powerOpen: root.ui.powerMenuOpen
        powerFocus: root.powerFocus
        onSubmit: root.submit()
        onOpenPower: root.openPower()
        onPreviousSong: if (!root.ui.fakeMedia) MprisController.previous()
        onToggleSong: if (!root.ui.fakeMedia) MprisController.togglePlaying()
        onNextSong: if (!root.ui.fakeMedia) MprisController.next()
    }
}
