pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Notifications
import qs.modules.common.store
import qs.modules.common.act
import "notifications/codes.js" as Codes

/**
 * Provides extra features not in Quickshell.Services.Notifications:
 *  - Persistent storage
 *  - Popup notifications, with timeout
 *  - Notification groups by app
 */
Singleton {
	id: root
    component Notif: QtObject {
        id: wrapper
        required property int notificationId // Could just be `id` but it conflicts with the default prop in QtObject
        property Notification notification
        // our own scripts name a file or a Settings page in a hint and exit; the shell draws the buttons and
        // runs them (nexusActions / runNexusAction). Saved with the entry, so they still work after a restart.
        property string nexusFile: `${notification?.hints?.["x-nexus-file"] ?? ""}`
        property string nexusPage: `${notification?.hints?.["x-nexus-settings"] ?? ""}`
        property string nexusRestore: { // an older copy of the settings, as store/SafeFile.qml keeps them: any program can send the hint
            const path = `${notification?.hints?.["x-nexus-restore"] ?? ""}`, good = `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/nexus/good/`;
            return path.startsWith(good) && /^config_nexusos_config\.json\.(before|day)-[\d-]+$/.test(path.slice(good.length)) ? path : "";
        }
        property bool nexusReminder: `${notification?.hints?.["x-nexus-reminder"] ?? ""}` !== "" // nexus-reminder
        property string nexusBreak: `${notification?.hints?.["x-nexus-break"] ?? ""}` // Breaks: "eyes", "move" or "bed"
        property string nexusEvent: `${notification?.hints?.["x-nexus-event"] ?? ""}` // an event with a video call (CalendarEvents)
        property list<var> actions: root.nexusActions(nexusFile, nexusPage, nexusReminder, nexusRestore, nexusEvent, nexusBreak).concat(root.codeActions(wrapper)).concat((notification?.actions ?? []).map((action) => ({
            "identifier": action.identifier,
            "text": action.text,
        })))
        // the sender takes a written reply (only while it still runs, so not after a restart of the shell)
        property bool canReply: notification?.hasInlineReply ?? false
        property string replyPlaceholder: `${notification?.hints?.["x-kde-reply-placeholder-text"] ?? ""}` || Translation.tr("Reply")
        property bool popup: false
        property bool counted: false // it is one of `unread`
        property bool held: false // came while nobody could see it (see `away`)
        property bool passing: false // held, and meant for a moment only (a new song): stays in the list, is not counted
        property string kind: `${notification?.hints?.category ?? ""}`
        property bool looked: false // the pointer is on its card: the time stands still
        onPopupChanged: if (!popup) looked = false
        property bool exiting: false // a popup timing out plays its exit before it is dropped
        property bool isTransient: notification?.hints.transient ?? false
        property string appIcon: notification?.appIcon ?? ""
        property string appName: notification?.appName ?? ""
        property string body: notification?.body ?? ""
        property string image: notification?.image ?? ""
        property string summary: notification?.summary ?? ""
        property double time
        property string urgency: notification?.urgency.toString() ?? "normal"
        // download-type notifications send the "value" hint (0..100); -1 = none
        property int progress: {
            const v = notification?.hints?.value;
            return (v === undefined || v === null || isNaN(Number(v))) ? -1 : Math.max(0, Math.min(100, Math.round(Number(v))));
        }
        property Timer timer
        property string told: "" // what it said when it was shown last, see changed()
        readonly property Connections sender: Connections {
            target: wrapper.notification ?? null
            function onSummaryChanged() { Qt.callLater(root.changed, wrapper); }
            function onBodyChanged() { Qt.callLater(root.changed, wrapper); }
            function onUrgencyChanged() { Qt.callLater(root.changed, wrapper); }
            function onHintsChanged() { Qt.callLater(root.changed, wrapper); }
        }

        onNotificationChanged: {
            if (notification === null) {
                if (root.list.includes(wrapper)) root.withdrawn(notificationId); // by the program, not by the user here
                root.discardNotification(notificationId);
            }
        }
    }

    function notifToJSON(notif) {
        return {
            "notificationId": notif.notificationId,
            "actions": notif.actions,
            "nexusFile": notif.nexusFile || undefined, // left out when empty
            "nexusPage": notif.nexusPage || undefined,
            "nexusRestore": notif.nexusRestore || undefined,
            "nexusReminder": notif.nexusReminder || undefined,
            "nexusEvent": notif.nexusEvent || undefined,
            "nexusBreak": notif.nexusBreak || undefined,
            "appIcon": notif.appIcon,
            "appName": notif.appName,
            "body": notif.body,
            "image": notif.image,
            "summary": notif.summary,
            "time": notif.time,
            "held": notif.held || undefined,
            "passing": notif.passing || undefined,
            "kind": notif.passing ? notif.kind : undefined,
            "urgency": notif.urgency,
        }
    }

    component NotifTimer: Timer {
        required property int notificationId
        interval: 7000
        running: true
        onTriggered: () => {
            const index = root.list.findIndex((notif) => notif?.notificationId === notificationId);
            const notifObject = root.list[index];
            // already gone (cleared/dismissed before the timeout): without this check a TypeError skips destroy()
            // below and leaks the timer
            if (!notifObject) { destroy(); return; }
            if (notifObject.isTransient) root.discardNotification(notificationId);
            else root.timeoutNotification(notificationId);
            destroy()
        }
    }

    property bool silent: false

    // ---- Do Not Disturb on a schedule ----------------------------------------------
    // Windows 11 "Turn on do not disturb automatically: during these times" / macOS Focus schedule. Edge-triggered
    // like end-4's Hyprsunset (manualActive): `silent` flips only when the window starts or ends, so a manual
    // toggle in between holds until the next edge. When DND ends, quietSummary(n) reports the notifications that
    // arrived meanwhile (KDE Plasma 6.5 "missed N while in Do Not Disturb"); the island shows it.
    signal quietSummary(int missed)
    readonly property var quietCfg: Config.options?.notifications?.schedule ?? null
    readonly property bool quietEnabled: (Config.ready ?? false) && (root.quietCfg?.enable ?? false)
    readonly property string quietKey: `${root.quietEnabled}|${root.quietCfg?.from}|${root.quietCfg?.to}|${root.quietCfg?.days}`
    // minute tick for the quiet-hours check; DateTime.minutes is the reload-safe copy of the clock (see DateTime.now)
    readonly property int quietClock: DateTime.minutes
    property bool quietInWindow: false
    property double silentSince: 0
    function quietMinutes(s) { const p = `${s ?? ""}`.split(":"); return p.length === 2 ? Number(p[0]) * 60 + Number(p[1]) : NaN; }
    function quietNow() {
        const c = root.quietCfg;
        if (!root.quietEnabled || !c) return false;
        const d = new Date(), t = d.getHours() * 60 + d.getMinutes();
        const from = root.quietMinutes(c.from), to = root.quietMinutes(c.to);
        if (isNaN(from) || isNaN(to) || from === to) return false;
        const inside = from < to ? (t >= from && t < to) : (t >= from || t < to);
        if (!inside) return false;
        // overnight windows belong to the day they start (Fri 22:00 -> Sat 07:00 is a weekday night)
        const started = (from > to && t < to) ? new Date(d.getFullYear(), d.getMonth(), d.getDate() - 1) : d; // not 24 h: a day can have 23
        const wd = started.getDay(), weekend = wd === 0 || wd === 6;
        return c.days === "weekdays" ? !weekend : c.days === "weekends" ? weekend : true;
    }
    function quietEvaluate() {
        const now = root.quietNow();
        if (now === root.quietInWindow) return;
        root.quietInWindow = now;
        // the schedule's end doesn't cut a longer timed one short, nor the one that was asked for until it is turned off
        root.silent = now || root.focusHold || root.dndUntil > Date.now() || (Persistent.ready && Persistent.states.notifications.silent);
    }
    onQuietClockChanged: { root.quietEvaluate(); root.expireTimers(); }
    onQuietKeyChanged: root.quietEvaluate()
    onSilentChanged: {
        root.keepSilent();
        if (!root.silent && root.timersReady && root.dndUntil > 0) Config.options.notifications.dndUntil = 0; // turned off by hand
        if (root.silent) { root.silentSince = Date.now(); return; }
        if (root.silentSince <= 0) return;
        const since = root.silentSince;
        root.silentSince = 0;
        const missed = root.list.filter(n => n && n.counted && n.time >= since).length; // as the bar counts
        if (missed > 0) root.quietSummary(missed);
    }

    // ---- mute an app, or Do Not Disturb, for a while ------------------------------------------
    // DMS (MIT) NotificationActions.qml (mute 1 h / 4 h), DndPresets.qml, SettingsData addMuteRuleForApp(expiresAt) /
    // pruneExpiredNotificationRules, SessionData doNotDisturbUntil. Expiry times live in config.json, so they survive
    // a restart; a one-shot timer ends them.
    readonly property bool timersReady: Config.ready ?? false
    readonly property double dndUntil: Config.options?.notifications?.dndUntil ?? 0
    property bool focusHold: false // Focus mode holds Do Not Disturb (FocusMode.qml): a timer that ends meanwhile leaves it on
    onTimersReadyChanged: root.restoreTimers()
    // "until I turn it off" also holds after a restart
    function keepSilent() { if (Persistent.ready) Persistent.states.notifications.silent = root.silent && !root.focusHold && !root.quietInWindow && root.dndUntil === 0; }
    readonly property bool statesReady: Persistent.ready
    onStatesReadyChanged: if (statesReady && Persistent.states.notifications.silent) root.silent = true
    function restoreTimers() {
        if (!root.timersReady) return;
        root.expireTimers();
        if (root.dndUntil > 0) root.silent = true;
    }
    function expireTimers() {
        if (!root.timersReady) return;
        const c = Config.options.notifications, now = Date.now();
        if (c.mutedUntil.some(m => !(m?.until > now))) c.mutedUntil = c.mutedUntil.filter(m => m?.until > now);
        if (c.dndUntil > 0 && c.dndUntil <= now) {
            c.dndUntil = 0;
            if (!root.focusHold) root.silent = root.quietInWindow; // still on inside the scheduled hours
        }
    }
    // ends on time instead of up to a minute late; the minute tick stays as the backstop
    readonly property double nextExpiry: !root.timersReady ? 0
        : [root.dndUntil, ...Config.options.notifications.mutedUntil.map(m => m?.until ?? 0)].filter(t => t > 0).reduce((a, b) => a > 0 ? Math.min(a, b) : b, 0)
    onNextExpiryChanged: {
        expiryTimer.stop();
        if (root.nextExpiry <= 0) return;
        expiryTimer.interval = Math.max(50, Math.min(2000000000, root.nextExpiry - Date.now() + 50));
        expiryTimer.start();
    }
    Timer {
        id: expiryTimer
        onTriggered: root.expireTimers()
    }
    function setDnd(on, minutes) { // minutes 0 = until turned off, -1 = that too, and the end of the scheduled hours does not count
        Config.options.notifications.dndUntil = on && minutes > 0 ? Date.now() + minutes * 60000 : 0;
        root.silent = on;
        root.keepSilent();
        if (on && minutes < 0 && Persistent.ready) Persistent.states.notifications.silent = true;
    }
    function mutedUntil(appName) { // 0 = no timed mute
        const m = (Config.options?.notifications?.mutedUntil ?? []).find(x => x?.app === appName);
        return m && m.until > Date.now() ? m.until : 0;
    }
    function mute(appName, minutes) { // minutes 0 = until unmuted
        if (!appName) return;
        root.unmute(appName);
        const c = Config.options.notifications;
        if (minutes > 0) c.mutedUntil = [...c.mutedUntil, { "app": appName, "until": Date.now() + minutes * 60000 }];
        else c.mutedApps = [...c.mutedApps, appName];
        root.popupList.filter(n => n.appName === appName).forEach(n => root.timeoutNotification(n.notificationId));
    }
    function unmute(appName) {
        const c = Config.options.notifications;
        if (c.mutedApps.includes(appName)) c.mutedApps = c.mutedApps.filter(a => a !== appName);
        if (c.mutedUntil.some(m => m?.app === appName)) c.mutedUntil = c.mutedUntil.filter(m => m?.app !== appName);
    }
    readonly property string dndText: !root.silent ? Translation.tr("Do not disturb")
        : root.dndUntil > 0 ? Translation.tr("Do not disturb until %1").arg(DateTime.untilText(root.dndUntil)) : Translation.tr("Do not disturb is on")
    // menu entries ({ icon, label, act } or { header }) shared by the card's menu, the Dashboard rows and the Dashboard bell
    function muteEntries(appName) {
        if (!appName) return [];
        const E = (icon, label, act) => ({ "icon": icon, "label": label, "act": act });
        const head = { "header": appName }; // names what the menu acts on (DankMaterialShell NotificationActions)
        if (root.isMuted(appName)) {
            const u = root.mutedUntil(appName);
            return [head, E("notifications", u > 0 ? Translation.tr("Unmute (until %1)").arg(DateTime.untilText(u)) : Translation.tr("Unmute"), () => root.unmute(appName))];
        }
        return [head, E("notifications_paused", Translation.tr("Mute for 1 hour"), () => root.mute(appName, 60)),
                E("notifications_paused", Translation.tr("Mute for 4 hours"), () => root.mute(appName, 240)),
                E("notifications_off", Translation.tr("Mute always"), () => root.mute(appName, 0))];
    }
    function dndEntries() {
        const E = (icon, label, act) => ({ "icon": icon, "label": label, "act": act });
        const morning = new Date();
        morning.setDate(morning.getDate() + 1);
        morning.setHours(8, 0, 0, 0);
        return [{ "header": Translation.tr("Do not disturb") }].concat(root.silent ? [E("notifications_active", Translation.tr("Turn off"), () => root.setDnd(false, 0))] : []).concat([
            E("timer", Translation.tr("For 30 minutes"), () => root.setDnd(true, 30)),
            E("timer", Translation.tr("For 1 hour"), () => root.setDnd(true, 60)),
            E("timer", Translation.tr("For 4 hours"), () => root.setDnd(true, 240)),
            E("wb_sunny", Translation.tr("Until %1").arg(DateTime.untilText(morning.getTime())), () => root.setDnd(true, (morning.getTime() - Date.now()) / 60000)),
            E("notifications_off", Translation.tr("Until I turn it off"), () => root.setDnd(true, -1))]);
    }

    // ---- popup or island capsule (pick one) ---------------------------------------------
    // A notification gets the full popup only when it needs more than a glance: real actions (the
    // "default" click action doesn't count), an image, urgent, or progress. Everything else is a short
    // capsule on the Dynamic Island. The island calls glance(n); the popup shows popupList.
    function isMuted(appName) { return (Config.options?.notifications?.mutedApps ?? []).includes(appName ?? "") || root.mutedUntil(appName ?? "") > 0; }
    // the capsule has one line for the title and one for the text (328 px); a notice that needs more gets the full card
    TextMetrics { id: titleWidth; font.family: Appearance.font.family.main; font.pixelSize: Appearance.font.pixelSize.smallie }
    TextMetrics { id: bodyWidth; font.family: Appearance.font.family.main; font.pixelSize: Appearance.font.pixelSize.smaller }
    // the text without its markup: only tags of the markup go ("a<b and c>d" stays), entities become their characters
    function bodyLines(n) {
        return (n?.body ?? "").replace(/<br\s*\/?>|<\/(p|div|li|tr|h[1-6])>/gi, "\n")
            .replace(/<\/?(a|b|i|u|s|p|em|strong|small|big|sub|sup|span|font|div|img|center|code|tt|pre|blockquote|ul|ol|li|table|tr|td|th|h[1-6]|hr|html|body)(\s+[\w:-]+\s*=[^<>]*|\s*)\/?>/gi, "")
            .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&apos;/g, "'")
            .replace(/&#(?:x([0-9a-f]{1,6})|(\d{1,7}));/gi, (all, hex, dec) => { const c = hex ? parseInt(hex, 16) : parseInt(dec); return c > 0 && c < 0x110000 ? String.fromCodePoint(c) : all; }) // "&#x27;"
            .replace(/&nbsp;/g, " ").replace(/&amp;/g, "&").trim();
    }
    function plainBody(n) { return root.bodyLines(n).replace(/\s+/g, " "); }
    function fitsCapsule(n) {
        titleWidth.text = [n?.summary ?? "", n?.appName ?? ""].filter(x => x !== "").join(" · ");
        bodyWidth.text = root.plainBody(n);
        return titleWidth.advanceWidth <= 300 && bodyWidth.advanceWidth <= 316;
    }
    property bool capsuleTaken: false // the island shows the music card or a page of its own (DynamicIsland)
    function wantsPopup(n) {
        if (!n) return false;
        if (!GlobalStates.barOpen || Config.options.bar.vertical || root.capsuleTaken) return true; // no island to show the capsule
        if (!root.fitsCapsule(n)) return true;
        const acts = (n.actions ?? []).filter(a => a.identifier !== "default");
        return acts.length > 0 || (n.canReply ?? false) || ((n.image ?? "") !== "" && !(n.image ?? "").startsWith("image://icon/")) || parseInt(n.urgency ?? "1") >= 2 || (n.progress ?? -1) >= 0;
    }
    // Do Not Disturb holds back banners, but an urgent one (battery critically low, a failing disk) still
    // shows: GNOME Shell messageTray (urgency CRITICAL bypasses busy), macOS "time-sensitive". The list surfaces
    // (Dashboard, sidebar) still take it, since the user is already looking at it there.
    readonly property bool listInhibited: (GlobalStates?.sidebarRightOpen ?? false) || listShown
    function inhibitedFor(n) { return root.popupInhibited && !(root.silent && !root.listInhibited && parseInt(n?.urgency ?? "1") >= 2); }
    readonly property bool hasCriticalPopup: root.popupList.some(n => parseInt(n?.urgency ?? "1") >= 2)
    function glance(n) { return !!n && !root.silent && !root.listShown && !root.isMuted(n.appName) && !n.popup; } // not beside an open list

    // ---- while nobody can see the screen (locked, or off) ----------------------------------------
    // GNOME Shell messageTray.js: a banner's time only runs out while the user is there, and what waits is shown urgent
    // first. Android (heads-up) and macOS never replay the rest, it waits in the list: here that is one line.
    // Nothing of this reaches the lock screen: a card that is held back is no popup until the screen is open.
    readonly property string awayNow: GlobalStates.screenLocked ? "locked" : !HyprlandData.screensOn ? "off" : ScreenShare.hold ? "shared" : "" // why; the first one counts
    readonly property bool away: root.awayNow !== ""
    readonly property bool dark: root.away && root.awayNow !== "shared" // nobody sees the screen
    property string awayLast: "" // the reason that ended last, until welcome() has dealt with what came
    property var waitingCards: [] // ids, shown one after another
    property int lastCard: -1
    property double lastCardAt: 0
    signal awaySummary(missed: var, reason: string) // the ones that get no card of their own
    onAwayNowChanged: {
        if (root.awayNow === "") return;
        root.awayLast = root.awayNow;
        if (root.awayNow === "shared") { root.shareStarts(); return; }
        root.popupList.forEach(n => n.timer?.stop());
        root.list.forEach(n => { if (n && root.waitingCards.includes(n.notificationId)) n.held = true; });
        root.waitingCards = [];
        root.heldAgain();
    }
    // While a program shares the screen (services/ScreenShare.qml; KDE Plasma "Do not disturb while screen sharing") the
    // others in the call would read along: everything waits in the list, one line at the end says how many. Urgent ones
    // and the desktop's own answers to a click still show.
    readonly property var ownNames: ["NexusOS", "Files", "Screenshot", Translation.tr("Screenshot"), "Screen recording", "Clipboard", "Displays", "Wallpaper switcher", "Text selection"]
    function showsShared(n) { return parseInt(n.urgency ?? "1") >= 2 || root.ownNames.includes(n.appName); }
    function shareStarts() {
        root.popupList.forEach(n => { // what is up now would stay in the picture; a reply being written stays
            if (root.replyingId === n.notificationId) return;
            if (root.showsShared(n)) { n.timer?.restart(); return; }
            n.timer?.destroy();
            n.timer = null;
            n.popup = false;
            root.keep(n);
        });
        // opened from the lock screen into a running call: the urgent ones of that time do not wait for its end
        const show = root.list.filter(n => n && (n.held || root.waitingCards.includes(n.notificationId)) && root.showsShared(n) && !root.isOver(n));
        root.list.forEach(n => { if (n && root.waitingCards.includes(n.notificationId)) n.held = true; });
        show.forEach(n => n.held = false);
        root.waitingCards = show.map(n => n.notificationId);
        root.heldAgain();
        root.triggerListChange();
    }
    // Of the messages meant for a moment only the newest of its kind stays (ten songs, one entry), when the program names a
    // kind or is a running media player. What somebody wrote always stays: no kind, or a chat, mail or call one. Browsers
    // and programs built on one are players too while a page plays, but their messages may be a web chat's.
    function folds(n) {
        if (n.kind !== "") return !/^(im|email|call|presence)\b/.test(n.kind);
        const names = [n.appName, `${n.notification?.hints?.["desktop-entry"] ?? ""}`].filter(x => x).map(x => x.toLowerCase());
        return Mpris.players.values.some(p => !/^org\.mpris\.MediaPlayer2\.(chromium|chrome|brave|firefox|edge|vivaldi|opera|plasma-browser)/i.test(p.dbusName ?? "")
            && [p.identity, p.desktopEntry].some(x => x && names.includes(x.toLowerCase())));
    }
    // into the list, unseen
    function keep(n) {
        n.held = root.holds(n);
        n.passing = n.held && n.isTransient && parseInt(n.urgency ?? "1") < 2;
        if (!n.passing || !root.folds(n)) return;
        root.list.filter(x => x && x !== n && x.held && x.passing && x.appName === n.appName && x.kind === n.kind)
            .forEach(x => root.discardNotification(x.notificationId));
    }
    // the shell started again in the middle of it: what was held before still counts at the end
    property var heldBefore: []
    function heldAgain() {
        if (root.awayNow === "" || root.heldBefore.length === 0) return; // (`away` may still be the old one here)
        root.awayLast = root.awayNow;
        root.list.forEach(n => { if (n && root.heldBefore.includes(n.notificationId)) n.held = true; });
        root.heldBefore = [];
    }
    Timer { running: root.heldBefore.length > 0; interval: 10000; onTriggered: root.heldBefore = [] }
    Timer {
        interval: 800 // the bar and the desktop have to be back first
        running: root.awayLast !== "" && !root.away
        onTriggered: root.welcome()
    }
    // would be shown as if it were now: a call nobody took, a timer that has rung, a battery that is charging again
    function isOver(n) {
        if (n.appName === "Shell" && `${n.appIcon} ${n.image}`.includes("battery-empty")) // notify-send -i: an image today, an icon before
            return !Battery.isCriticalAndNotCharging;
        return Date.now() - n.time > 60000 && (n.appName === "Pomodoro" || /^call(\.incoming)?$/.test(`${n.notification?.hints?.category ?? ""}`));
    }
    function holds(n) {
        if (root.awayNow === "shared") return !root.listShown && !root.showsShared(n); // also passing ones: nobody saw them
        return root.away;
    }
    function welcome() {
        const reason = root.awayLast;
        root.awayLast = "";
        root.popupList.forEach(n => { // on screen when it went dark: the time starts anew
            if (root.isOver(n)) root.dropOver(n);
            else if (root.replyingId !== n.notificationId) n.timer?.restart();
        });
        const held = root.list.filter(n => n?.held);
        held.forEach(n => n.held = false);
        if (held.length > 0) root.save();
        held.filter(n => n.isTransient && root.isOver(n)).forEach(n => root.dropOver(n));
        if (root.listInhibited) return; // they are in the open list
        const fresh = held.filter(n => root.list.includes(n) && !n.passing && !root.isMuted(n.appName));
        if (reason === "shared") { // one line, no cards: the call is often still open
            if (!root.silent && fresh.length > 0) root.awaySummary(fresh, reason);
            return;
        }
        const urgent = n => parseInt(n.urgency ?? "1") >= 2;
        const cards = fresh.filter(n => !root.isOver(n) && !root.inhibitedFor(n) && (urgent(n) || n.canReply || n.actions.some(a => a.identifier !== "default")))
            .sort((a, b) => (urgent(b) - urgent(a)) || b.time - a.time).slice(0, 3);
        const rest = fresh.filter(n => !cards.includes(n));
        // a single one that needs more room than the capsule
        if (!root.silent && rest.length === 1 && !root.isOver(rest[0]) && root.wantsPopup(rest[0]) && cards.length < 3) cards.push(rest.pop());
        root.waitingCards = cards.map(n => n.notificationId);
        if (!root.silent && rest.length > 0) root.awaySummary(rest, reason); // Do Not Disturb counts its own at its end
    }
    Connections { // plugged in: "plug in now" goes away
        target: Battery
        function onIsCriticalAndNotChargingChanged() { if (!Battery.isCriticalAndNotCharging) root.popupList.filter(n => n.appName === "Shell" && root.isOver(n)).forEach(n => root.dropOver(n)); }
    }
    function dropOver(n) {
        if (n.isTransient) root.discardNotification(n.notificationId);
        else root.timeoutNotification(n.notificationId);
    }
    Timer {
        interval: 400
        repeat: true
        running: root.waitingCards.length > 0 && !root.dark
        onTriggered: {
            // the next one when this one is gone; an urgent one stays, so the next comes under it after the usual time
            const last = root.list.find(n => n?.notificationId === root.lastCard);
            if (last?.popup && (last.timer || Date.now() - root.lastCardAt < (Config?.options.notifications.timeout ?? 7000))) return;
            const id = root.waitingCards[0];
            root.waitingCards = root.waitingCards.slice(1);
            const n = root.list.find(x => x?.notificationId === id);
            if (!n || n.popup || root.inhibitedFor(n) || root.isMuted(n.appName) || root.isOver(n)) return;
            root.lastCard = id;
            root.lastCardAt = Date.now();
            root.popUp(n);
        }
    }
    // The sender changed a notification it had sent (same id). A new title, a new text or a new urgency is news: a card
    // that has gone comes back. The steps of a download are not, they only keep the card up that is still there.
    function tellOf(n) { return JSON.stringify([n.summary, n.progress < 0 ? n.body : "", parseInt(n.urgency ?? "1") >= 2]); }
    function changed(n) {
        if (!n?.notification || !root.list.includes(n)) return;
        const now = root.tellOf(n), news = now !== n.told;
        n.told = now;
        if (n.popup) {
            if (n.exiting) n.exiting = false; // it was just leaving
            if (!root.dark && root.replyingId !== n.notificationId) {
                n.timer?.destroy();
                n.timer = null;
                root.popUp(n); // its time starts anew, or it stays now
            }
        } else if (news && !root.waitingCards.includes(n.notificationId)) {
            root.newAgain(n);
            if (root.dark || root.holds(n)) root.keep(n);
            else if (!root.inhibitedFor(n) && !root.isMuted(n.appName) && root.wantsPopup(n)) {
                n.timer?.destroy(); // a passing one that had the capsule only
                n.timer = null;
                n.held = false;
                root.popUp(n);
            }
            root.notify(n);
        }
        root.triggerListChange();
        root.save();
    }
    // a chat that keeps one message for "3 new": it waits to be read again, and stands where a new one would
    function newAgain(n) {
        if (root.listInhibited || root.isMuted(n.appName)) return;
        const read = !n.counted;
        if (read) { n.counted = true; root.unread++; }
        if (!read && Date.now() - n.time < 60000 && n.time >= root.silentSince) return;
        n.time = Date.now();
        root.list = [...root.list.filter(x => x !== n), n];
    }
    function popUp(n) { // the card, and its time unless it stays (urgent, or the sender said so)
        const t = n.notification?.expireTimeout ?? -1;
        n.popup = true;
        if (t !== 0 && parseInt(n.urgency ?? "1") < 2) n.timer = notifTimerComponent.createObject(root, {
            "notificationId": n.notificationId,
            "interval": t < 0 ? (Config?.options.notifications.timeout ?? 7000) : t,
            "running": !n.looked,
        });
    }

    // Do Not Disturb for other processes (e.g. the Settings app):
    // qs -c nexus ipc call notifications setDnd true
    IpcHandler {
        target: "notifications"
        function setDnd(on: bool): void {
            root.silent = on;
        }
        function dnd(): bool {
            return root.silent;
        }
        function setDndFor(minutes: real): void { // turns itself off again
            root.setDnd(true, minutes);
        }
        function mute(app: string, minutes: real): void { // minutes 0 = until unmuted
            root.mute(app, minutes);
        }
        function unmute(app: string): void {
            root.unmute(app);
        }
        function timers(): string {
            return JSON.stringify({ silent: root.silent, dndUntil: root.dndUntil, text: root.dndText, inWindow: root.quietInWindow,
                mutedApps: Config.options.notifications.mutedApps, mutedUntil: Config.options.notifications.mutedUntil });
        }
        function schedule(): string { 
            return JSON.stringify({ enable: root.quietEnabled, from: root.quietCfg?.from, to: root.quietCfg?.to,
                days: root.quietCfg?.days, inWindow: root.quietInWindow, silent: root.silent });
        }
        // one notification by id (scripts / tests clean up after themselves): qs -c nexus ipc call notifications discard 3
        function discard(id: int): void {
            root.discardNotification(id);
        }
        // checks without a click: the newest entries, and what a button does
        function list(n: int): string {
            return JSON.stringify(root.list.filter(x => !!x).slice(-Math.max(1, n)).map(x => ({ id: x.notificationId, app: x.appName, title: x.summary,
                popup: x.popup, live: x.notification !== null && x.notification !== undefined, actions: x.actions.map(a => `${a.identifier}=${a.text}`) })));
        }
        function invoke(id: int, action: string): void {
            root.attemptInvokeAction(id, action);
        }
        // dismiss every notification (Dashboard "clear all" does the same)
        function clear(): void {
            root.discardAllNotifications();
        }
    }
    property int unread: 0
    property var filePath: Directories.notificationsPath
    property list<Notif> list: []
    property var popupList: list.filter((notif) => notif?.popup); // null-safe (entries destroyed during a reload)
    // the surface that lists notifications is the Dashboard Overview (the right sidebar is off):
    // while it shows, popups are inhibited and showing it reads everything (end-4 GlobalStates
    // onSidebarRightOpenChanged: timeoutAll + markAllRead, moved to the surface that shows the list).
    property bool listShown: false // set by services/dashboard/Dashboard.qml
    onListShownChanged: if (listShown) { root.timeoutAll(); root.markAllRead(); }
    property bool popupInhibited: (GlobalStates?.sidebarRightOpen ?? false) || listShown || silent
    property var latestTimeForApp: ({})
    Component {
        id: notifComponent
        Notif {}
    }
    Component {
        id: notifTimerComponent
        NotifTimer {}
    }

    function stringifyList(list) {
        return JSON.stringify(list.filter(n => !!n).map((notif) => notifToJSON(notif))); // compact
    }

    // ---- bounded history, debounced saves ------------------------------------------------
    // DMS NotificationService (notificationHistoryMaxCount / MaxAgeDays, historySaveTimer) and caelestia
    // services/Notifs.qml (1 s saveTimer): at most 200 entries younger than 7 days, pruned on load, and
    // one compact write 1 s after the last change (a download's progress ticks don't rewrite the file each time).
    // caelestia#2322: an unbounded history meant 15 s startups.
    readonly property int historyMax: 200
    readonly property double historyMaxAgeMs: 7 * 24 * 3600 * 1000
    function save() { saveTimer.restart(); }
    Timer {
        id: saveTimer
        interval: 1000
        onTriggered: notifFileView.setText(root.stringifyList(root.list))
    }
    // drop entries past the cap or the age limit (objects are destroyed once the views have let go of them).
    // A dropped entry is closed on the server too, or a `notify-send -A` waiting for it never exits. Runs on every
    // new notification and once an hour.
    property var pruned: []
    function prune() {
        const cut = root.list.length - root.historyMax, oldest = Date.now() - root.historyMaxAgeMs;
        const gone = root.list.filter((n, i) => !!n && !n.popup && (i < cut || (n.time ?? 0) < oldest));
        if (gone.length === 0) return;
        root.list = root.list.filter(n => !gone.includes(n));
        root.forgetUnread(gone);
        const ids = gone.map(n => n.notificationId);
        notifServer.trackedNotifications.values.filter(n => ids.includes(n.id + root.idOffset)).forEach(n => n.expire());
        root.retire(gone);
        root.save();
    }
    Timer {
        interval: 3600000
        repeat: true
        running: true
        onTriggered: root.prune()
    }
    // Entries that left the list (dismissed, cleared, pruned) are QtObjects parented to this service: they and
    // their timers stay alive until destroyed. Destroy them once the views have let go (2 s, as for prune).
    function retire(objs) {
        const gone = objs.filter(n => !!n);
        if (gone.length === 0) return;
        root.pruned = root.pruned.concat(gone);
        pruneDestroy.restart();
    }
    Timer {
        id: pruneDestroy
        interval: 2000
        onTriggered: { const g = root.pruned; root.pruned = []; g.forEach(n => { if (n && !root.list.includes(n)) { if (n.timer) n.timer.destroy(); n.destroy(); } }); }
    }
    
    onListChanged: {
        // Update latest time for each app
        root.list.forEach((notif) => {
            if (!notif) return; // entries can be null while a reload tears the list down
            if (!root.latestTimeForApp[notif.appName] || notif.time > root.latestTimeForApp[notif.appName]) {
                root.latestTimeForApp[notif.appName] = Math.max(root.latestTimeForApp[notif.appName] || 0, notif.time);
            }
        });
        // Remove apps that no longer have notifications
        Object.keys(root.latestTimeForApp).forEach((appName) => {
            if (!root.list.some((notif) => notif?.appName === appName)) {
                delete root.latestTimeForApp[appName];
            }
        });
    }

    function appNameListForGroups(groups) {
        return Object.keys(groups).sort((a, b) => {
            // Sort by time, descending
            return groups[b].time - groups[a].time;
        });
    }

    function groupsForList(list) {
        const groups = Object.create(null); // a program may be called "constructor"
        list.forEach((notif) => {
            if (!notif) return; // as in onListChanged
            if (!groups[notif.appName]) {
                groups[notif.appName] = {
                    appName: notif.appName,
                    appIcon: notif.appIcon,
                    notifications: [],
                    time: 0
                };
            }
            groups[notif.appName].notifications.push(notif);
            // Always set to the latest time in the group
            groups[notif.appName].time = Math.max(groups[notif.appName].time, notif.time);
        });
        return groups;
    }

    property var groupsByAppName: groupsForList(root.list)
    property var popupGroupsByAppName: groupsForList(root.popupList)
    property list<string> appNameList: appNameListForGroups(root.groupsByAppName)
    property list<string> popupAppNameList: appNameListForGroups(root.popupGroupsByAppName)

    // Quickshell's notification IDs starts at 1 on each run, while saved notifications
    // can already contain higher IDs. This is for avoiding id collisions
    property int idOffset
    signal initDone();
    signal notify(notification: var);
    signal discard(id: int);
    signal withdrawn(id: int);
    signal timeout(id: var);

	NotificationServer {
        id: notifServer
        actionsSupported: true
        inlineReplySupported: true // the field is ReplyField.qml on the popup card
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        bodyMarkupSupported: true
        bodySupported: true
        imageSupported: true
        keepOnReload: false
        persistenceSupported: true

        onNotification: (notification) => {
            notification.tracked = true
            // a replacement (same id, e.g. download progress) updates the existing entry; Quickshell mostly changes the
            // Notification itself and does not come here for it (Notif.told, changed())
            const existing = root.list.find((notif) => notif?.notificationId === notification.id + root.idOffset);
            if (existing) {
                existing.notification = notification;   // keeps its time and place (no jumping while a download ticks)
                root.changed(existing);
                return;
            }
            const newNotifObject = notifComponent.createObject(root, {
                "notificationId": notification.id + root.idOffset,
                "notification": notification,
                "time": Date.now(),
            });
            newNotifObject.told = root.tellOf(newNotifObject);
			root.list = [...root.list, newNotifObject];
            root.prune();

            // Popup (apps muted in Settings > Notifications only go to the list)
            // Do Not Disturb still counts it as waiting (the bar badge, the lock screen count): only an
            // open list reads it at once (macOS / GNOME keep missed banners badged while DND is on)
            if (!root.listInhibited && !root.isMuted(notification.appName)) {
                newNotifObject.counted = true;
                root.unread++;
            }
            if (root.dark || root.holds(newNotifObject)) root.keep(newNotifObject);
            else if (!root.inhibitedFor(newNotifObject) && !root.isMuted(notification.appName) && root.wantsPopup(newNotifObject)) root.popUp(newNotifObject);
            // a transient notification (hint "transient": volume / media / "copied" toasts) that only got the island
            // glance leaves the history once the glance is over
            if (!newNotifObject.popup && !newNotifObject.held && newNotifObject.isTransient)
                newNotifObject.timer = notifTimerComponent.createObject(root, { "notificationId": newNotifObject.notificationId, "interval": 6000 });
            root.notify(newNotifObject);
            root.save();
        }
    }

    // `unread` feeds the bar badge and the lock screen: each entry that was counted takes its count with it when it leaves
    // the list. One that came while the list was open or its app was muted was never counted.
    property double lastReadAt: 0
    function markAllRead() {
        root.unread = 0;
        root.waitingCards = [];
        if (root.list.some(n => n?.held)) root.save();
        root.list.forEach(n => { if (n) n.held = n.counted = false; });
        root.lastReadAt = Date.now();
    }
    function forgetUnread(objs) {
        const n = objs.filter(x => x?.counted).length;
        if (n > 0) root.unread = Math.max(0, root.unread - n);
    }

    function discardNotification(id) {
        const index = root.list.findIndex((notif) => notif?.notificationId === id);
        const notifServerIndex = notifServer.trackedNotifications.values.findIndex((notif) => notif.id + root.idOffset === id);
        if (index !== -1) {
            const gone = root.list.splice(index, 1);
            root.forgetUnread(gone);
            root.retire(gone);
            triggerListChange()
            root.save();
        }
        if (notifServerIndex !== -1) {
            notifServer.trackedNotifications.values[notifServerIndex].dismiss()
        }
        root.discard(id); // Emit signal
    }

    function discardAllNotifications() {
        root.unread = 0;
        root.retire(root.list);
        root.list = []
        triggerListChange()
        root.save();
        Array.from(notifServer.trackedNotifications.values).forEach((notif) => { // a copy: each one leaves the list while it is walked
            notif.dismiss()
        })
    }

    // hover on a popup card pauses its timeout; leaving restarts it
    function pauseTimeout(id) {
        const n = root.list.find((notif) => notif?.notificationId === id);
        if (n) n.looked = true;
        if (n?.timer) n.timer.stop();
    }
    function resumeTimeout(id) {
        const n = root.list.find((notif) => notif?.notificationId === id);
        if (n) n.looked = false;
        if (n?.timer && n.popup && !root.dark && root.replyingId !== id) n.timer.restart();
    }

    // (caelestia modules/notifications/Content.qml: ListView.onRemove -> delayRemove, slide out, then
    // remove): a popup that times out first flies off (NotificationCard watches `exiting`), then leaves the
    // popup list 260 ms later. Reduce motion: at once.
    function timeoutNotification(id) {
        const index = root.list.findIndex((notif) => notif?.notificationId === id);
        const n = root.list[index];
        if (n != null && n.popup && !Appearance.reduceMotion && !n.exiting) {
            n.exiting = true;
            exitTimerComponent.createObject(root, { "notificationId": id });
            return;
        }
        if (n != null) { n.popup = false; n.exiting = false; }
        root.timeout(id);
    }
    Component {
        id: exitTimerComponent
        Timer {
            required property int notificationId
            // the card's fly-out scales with Animation speed, so the drop waits as long
            interval: Appearance.animation.elementMoveExit.duration + 60 // 260 ms at 1x
            running: true
            onTriggered: {
                const n = root.list.find(x => x?.notificationId === notificationId);
                if (n && !n.exiting) { destroy(); return; } // it got something new to say meanwhile
                if (n) { n.popup = false; n.exiting = false; }
                root.timeout(notificationId);
                destroy();
            }
        }
    }

    function timeoutAll() {
        root.popupList.forEach((notif) => {
            root.timeout(notif.notificationId);
        })
        root.popupList.forEach((notif) => {
            notif.popup = false;
        });
    }

    // ---- buttons for our own notifications -------------------------------------------------
    // Caelestia plugin notifdata.cpp (GPL-3.0): the notification carries the action as a hint and the shell runs it,
    // so the sender can exit. Here the hint is only a path or a page name, and the verbs are fixed: a hint never
    // carries a command. Button set: Noctalia screenshot_service.cpp notifySaved (MIT).
    function nexusActions(file, page, reminder, restore, event, rest) {
        const A = (id, text) => ({ "identifier": id, "text": text });
        if (reminder) return [A("nexus:done", Translation.tr("Done")), A("nexus:snooze", Translation.tr("Again in 10 min"))];
        if (rest) return [A("nexus:later", rest === "bed" ? Translation.tr("Again in 10 min") : Translation.tr("In 3 minutes")), A("nexus:skip", rest === "bed" ? Translation.tr("Done") : Translation.tr("Skip"))];
        if (event) return [A("default", Translation.tr("Join")), A("nexus:join", Translation.tr("Join"))];
        if (restore) return [A("nexus:restore", Translation.tr("Put them back"))];
        if (file.startsWith("/")) {
            const image = /\.(png|jpe?g|webp)$/i.test(file), temp = /^\/(tmp|run)\//.test(file); // clipboard-only shots
            return [A("default", Translation.tr("Open")), A("nexus:open", Translation.tr("Open"))]
                .concat(image ? [A("nexus:edit", Translation.tr("Edit"))] : [])
                .concat(temp ? [] : [A("nexus:reveal", Translation.tr("Show in Files")), A("nexus:trash", Translation.tr("Delete"))]);
        }
        if (page !== "") return [A("default", Translation.tr("Open")), A("nexus:open", Translation.tr("Open %1").arg(page))];
        return [];
    }
    function codeOf(n) { return Codes.code(n?.summary, root.bodyLines(n)); }
    function codeActions(n) { return root.codeOf(n) !== "" ? [{ "identifier": "nexus:code", "text": Translation.tr("Copy code") }] : []; }
    signal opening() // something comes up because a notification was clicked: what lies over the windows makes room (Dashboard)
    function runNexusAction(n, identifier) {
        if (identifier === "nexus:code") {
            Quickshell.clipboardText = root.codeOf(n);
            root.discardNotification(n.notificationId);
            return true;
        }
        if (n?.nexusReminder) {
            if (identifier === "nexus:snooze") Act.launch([`${Quickshell.env("HOME")}/.local/bin/nexus-reminder`, "add", "10", n.summary], Translation.tr("No new reminder for %1").arg(n.summary));
            root.discardNotification(n.notificationId);
            return true;
        }
        if (n?.nexusBreak) {
            const bed = n.nexusBreak === "bed";
            if (identifier === "nexus:later") bed ? Breaks.bedLater() : Breaks.later();
            else if (identifier === "nexus:skip" && !bed) Breaks.skip();
            root.discardNotification(n.notificationId);
            return true;
        }
        if (n?.nexusEvent) {
            if (!["default", "nexus:join"].includes(identifier)) return false;
            root.opening();
            CalendarEvents.joinKey(n.nexusEvent);
            root.discardNotification(n.notificationId);
            return true;
        }
        if (n?.nexusRestore) {
            if (identifier !== "nexus:restore") return false;
            Quickshell.execDetached(["sh", "-c", 'out=$("$HOME/.local/bin/nexus-config-set" --restore "$1" 2>&1); notify-send -a NexusOS -i "$([ $? = 0 ] && echo object-select-symbolic || echo dialog-warning-symbolic)" -- "$2" "$out"', "sh", n.nexusRestore, Translation.tr("Settings")]);
            root.discardNotification(n.notificationId);
            return true;
        }
        if (!n || (n.nexusFile === "" && n.nexusPage === "")) return false;
        const verb = identifier === "default" ? "open" : identifier.startsWith("nexus:") ? identifier.slice(6) : "";
        if (!["open", "edit", "reveal", "trash"].includes(verb)) return false;
        if (verb !== "trash") root.opening();
        if (!n.nexusFile.startsWith("/")) {
            Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "page", n.nexusPage]);
            root.discardNotification(n.notificationId);
            return true;
        }
        Quickshell.execDetached(["bash", "-c", `f=$2; say() { notify-send -a Files -i dialog-information -h int:transient:1 -- "$@"; }
[ -e "$f" ] || { say "File not found" "\${f##*/} was moved or deleted."; exit 0; }
case "$1" in
open) exec "$3" "Couldn't open \${f##*/}" -- xdg-open "$f" ;;
edit) exec "$3" "Couldn't edit \${f##*/}" -- swappy -f "$f" ;;
reveal) exec "$3" "Couldn't show \${f##*/}" -- nautilus --select "$f" ;;
trash) gio trash -- "$f" && say "Moved to trash" "\${f##*/}" || say "Couldn't delete the file" "\${f##*/}" ;;
esac`, "nexus-notif", verb, n.nexusFile, Act.tool]);
        // Delete is final for the entry; after the others it stays in the list (open it now, edit it later)
        if (verb === "trash") root.discardNotification(n.notificationId);
        else if (n.popup) root.timeoutNotification(n.notificationId);
        return true;
    }

    // ---- reply inside a notification -------------------------------------------------------
    // Noctalia notification_toast.cpp:2921-3132 (MIT): the timeout waits while the field is in use. replyingId is the
    // popup in reply mode; replyFocus says whether its window holds the keyboard (a click elsewhere gives it back,
    // and a half-written reply stays on screen until it is sent or cancelled).
    property int replyingId: -1
    property bool replyFocus: false
    function startReply(id) {
        const n = root.list.find(x => x?.notificationId === id);
        if (!n?.popup || n.exiting || !n.canReply) return;
        if (root.replyingId !== id) root.endReply();
        root.pauseTimeout(id);
        root.replyingId = id;
        root.replyFocus = true;
    }
    function endReply() {
        const id = root.replyingId;
        root.replyingId = -1;
        root.replyFocus = false;
        if (id !== -1) root.resumeTimeout(id);
    }
    function sendReply(id, text) {
        const n = root.list.find(x => x?.notificationId === id);
        root.endReply();
        if (!n?.canReply) return;
        const stays = n.notification.resident;
        n.notification.sendInlineReply(text.trim());
        if (stays) root.timeoutNotification(id);
        else root.discardNotification(id);
    }
    onPopupListChanged: if (root.replyingId !== -1 && !root.popupList.some(n => n?.notificationId === root.replyingId)) root.endReply()

    // the text of a notification as shown, for "Copy text"
    function plainText(n) {
        // markup bodies carry entities and <br>: copy what the card shows ("&amp;" -> "&")
        const b = root.bodyLines(n);
        const t = n?.summary ?? "";
        return b ? (t ? `${t}\n${b}` : b) : t;
    }

    function attemptInvokeAction(id, notifIdentifier) {
        if (notifIdentifier === "inline-reply") { root.startReply(id); return; }
        if (root.runNexusAction(root.list.find(n => n?.notificationId === id), notifIdentifier)) return;
        const notifServerIndex = notifServer.trackedNotifications.values.findIndex((notif) => notif.id + root.idOffset === id);
        if (notifServerIndex !== -1) {
            const notifServerNotif = notifServer.trackedNotifications.values[notifServerIndex];
            const action = notifServerNotif.actions.find((action) => action.identifier === notifIdentifier);
            const stays = action && notifServerNotif.resident; // "Next" of a music player: the message goes on after it
            action?.invoke()
            if (action && notifIdentifier === "default") root.opening();
            if (stays) {
                if (notifIdentifier === "default") root.timeoutNotification(id); // the card goes, the entry stays in the list
                return;
            }
        } 
        else {
            console.log("Notification not found in server: " + id)
        }
        root.discardNotification(id);
    }

    function triggerListChange() {
        root.list = root.list.slice(0)
    }

    function refresh() {
        notifFileView.reload()
    }

    Component.onCompleted: {
        root.restoreTimers()
    }

    SafeFile {
        history: false // cleared means gone
        id: notifFileView
        path: root.filePath
        label: "notification history"
        kind: "array"
        beforeFlush: () => { if (saveTimer.running) notifFileView.setText(root.stringifyList(root.list)); }
        onLoaded: {
            const fileContents = notifFileView.text()
            let saved = [];
            try { saved = JSON.parse(fileContents); } catch (e) { saved = []; }
            if (!Array.isArray(saved)) saved = [];
            // prune on load (age, then count: the newest 200 stay)
            const before = saved.length;
            const now = Date.now();
            saved = saved.filter(n => n && (now - (n.time ?? 0)) <= root.historyMaxAgeMs).slice(-root.historyMax);
            if (saved.length !== before) saveTimer.restart();
            const words = v => typeof v === "string" ? v : `${v ?? ""}`; // one missing field and the whole entry was gone
            root.list = saved.map((notif, i) => {
                return notifComponent.createObject(root, {
                    "notificationId": Number(notif.notificationId) || -2 - i, // -1 is "none"
                    // an app's own actions are meaningless once the server no longer tracks it; ours (from the hint) still work
                    "nexusFile": notif.nexusFile ?? "",
                    "nexusPage": notif.nexusPage ?? "",
                    "nexusRestore": notif.nexusRestore ?? "",
                    "passing": notif.passing ?? false,
                    "kind": notif.kind ?? "",
                    "nexusReminder": notif.nexusReminder ?? false,
                    "nexusEvent": notif.nexusEvent ?? "",
                    "nexusBreak": notif.nexusBreak ?? "",
                    "appIcon": words(notif.appIcon),
                    "appName": words(notif.appName),
                    "body": words(notif.body),
                    // a picture that was sent along lived in the shell before; its number now belongs to another message's picture
                    "image": /^image:\/\/(qsimage|qspixmap)\//.test(notif.image ?? "") ? "" : words(notif.image),
                    "summary": words(notif.summary),
                    "time": notif.time,
                    "urgency": words(notif.urgency ?? "1"),
                });
            });
            // Find largest notificationId
            let maxId = 0
            root.list.forEach((notif) => {
                maxId = Math.max(maxId, notif?.notificationId ?? 0)
            })

            root.idOffset = maxId
            root.heldBefore = saved.filter(n => n.held).map(n => n.notificationId);
            root.heldAgain();
            // the saved history counts as read (unread starts at 0), so dismissing an old entry takes nothing off
            root.list.forEach(n => { if (n && (n.time ?? 0) > root.lastReadAt) root.lastReadAt = n.time; })
            root.initDone()
        }
        onLoadFailed: (error) => {
            if(error == FileViewError.FileNotFound) {
                console.log("[Notifications] File not found, creating new file.")
                root.list = []
                notifFileView.setText(root.stringifyList(root.list));
            } else {
                console.log("[Notifications] Error loading file: " + error)
            }
        }
    }
}

