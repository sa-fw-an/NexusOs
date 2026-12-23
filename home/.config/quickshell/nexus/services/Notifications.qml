pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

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
        // delta-2: our own scripts name a file or a Settings page in a hint and exit; the shell draws the buttons and
        // runs them (nexusActions / runNexusAction). Saved with the entry, so they still work after a restart.
        property string nexusFile: `${notification?.hints?.["x-nexus-file"] ?? ""}`
        property string nexusPage: `${notification?.hints?.["x-nexus-settings"] ?? ""}`
        property bool nexusReminder: `${notification?.hints?.["x-nexus-reminder"] ?? ""}` !== "" // delta-6: nexus-reminder
        property list<var> actions: root.nexusActions(nexusFile, nexusPage, nexusReminder).concat((notification?.actions ?? []).map((action) => ({
            "identifier": action.identifier,
            "text": action.text,
        })))
        // delta-8: the sender takes a written reply (only while it still runs, so not after a restart of the shell)
        property bool canReply: notification?.hasInlineReply ?? false
        property string replyPlaceholder: `${notification?.hints?.["x-kde-reply-placeholder-text"] ?? ""}` || Translation.tr("Reply")
        property bool popup: false
        property bool exiting: false // a popup timing out plays its exit before it is dropped
        property bool isTransient: notification?.hints.transient ?? false
        property string appIcon: notification?.appIcon ?? ""
        property string appName: notification?.appName ?? ""
        property string body: notification?.body ?? ""
        property string image: notification?.image ?? ""
        property string summary: notification?.summary ?? ""
        property double time
        property string urgency: notification?.urgency.toString() ?? "normal"
        // NexusOS: download-type notifications send the "value" hint (0..100); -1 = none
        property int progress: {
            const v = notification?.hints?.value;
            return (v === undefined || v === null || isNaN(Number(v))) ? -1 : Math.max(0, Math.min(100, Math.round(Number(v))));
        }
        property Timer timer

        onNotificationChanged: {
            if (notification === null) {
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
            "nexusReminder": notif.nexusReminder || undefined,
            "appIcon": notif.appIcon,
            "appName": notif.appName,
            "body": notif.body,
            "image": notif.image,
            "summary": notif.summary,
            "time": notif.time,
            "urgency": notif.urgency,
        }
    }
    function notifToString(notif) {
        return JSON.stringify(notifToJSON(notif), null, 2);
    }

    component NotifTimer: Timer {
        required property int notificationId
        interval: 7000
        running: true
        onTriggered: () => {
            const index = root.list.findIndex((notif) => notif?.notificationId === notificationId);
            const notifObject = root.list[index];
            print("[Notifications] Notification timer triggered for ID: " + notificationId + ", transient: " + notifObject?.isTransient);
            // NexusOS: already gone (cleared/dismissed before the timeout): the TypeError here used to skip
            // destroy() below and leak this timer
            if (!notifObject) { destroy(); return; }
            if (notifObject.isTransient) root.discardNotification(notificationId);
            else root.timeoutNotification(notificationId);
            destroy()
        }
    }

    property bool silent: false

    // ---- gap-notif-quiet: Do Not Disturb on a schedule ----------------------------------------------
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
        const started = (from > to && t < to) ? new Date(d.getTime() - 86400000) : d;
        const wd = started.getDay(), weekend = wd === 0 || wd === 6;
        return c.days === "weekdays" ? !weekend : c.days === "weekends" ? weekend : true;
    }
    function quietEvaluate() {
        const now = root.quietNow();
        if (now === root.quietInWindow) return;
        root.quietInWindow = now;
        root.silent = now || root.dndUntil > Date.now(); // the schedule's end doesn't cut a longer timed one short
    }
    onQuietClockChanged: { root.quietEvaluate(); root.expireTimers(); }
    onQuietKeyChanged: root.quietEvaluate()
    onSilentChanged: {
        if (!root.silent && root.timersReady && root.dndUntil > 0) Config.options.notifications.dndUntil = 0; // turned off by hand
        if (root.silent) { root.silentSince = Date.now(); return; }
        if (root.silentSince <= 0) return;
        const since = root.silentSince;
        root.silentSince = 0;
        const missed = root.list.filter(n => n && (n.time ?? 0) >= since).length;
        if (missed > 0) root.quietSummary(missed);
    }

    // ---- delta-4: mute an app, or Do Not Disturb, for a while ------------------------------------------
    // DMS (MIT) NotificationActions.qml (mute 1 h / 4 h), DndPresets.qml, SettingsData addMuteRuleForApp(expiresAt) /
    // pruneExpiredNotificationRules, SessionData doNotDisturbUntil. Expiry times live in config.json, so they survive
    // a restart; a one-shot timer ends them.
    readonly property bool timersReady: Config.ready ?? false
    readonly property double dndUntil: Config.options?.notifications?.dndUntil ?? 0
    property bool focusHold: false // Focus mode holds Do Not Disturb (FocusMode.qml): a timer that ends meanwhile leaves it on
    onTimersReadyChanged: root.restoreTimers()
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
    function setDnd(on, minutes) { // minutes 0 = until turned off
        Config.options.notifications.dndUntil = on && minutes > 0 ? Date.now() + minutes * 60000 : 0;
        root.silent = on;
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
            E("notifications_off", Translation.tr("Until I turn it off"), () => root.setDnd(true, 0))]);
    }

    // ---- NexusOS: popup or island capsule (pick one) ---------------------------------------------
    // A notification gets the full popup only when it needs more than a glance: real actions (the
    // "default" click action doesn't count), an image, urgent, or progress. Everything else is a short
    // capsule on the Dynamic Island. The island calls glance(n); the popup shows popupList.
    function isMuted(appName) { return (Config.options?.notifications?.mutedApps ?? []).includes(appName ?? "") || root.mutedUntil(appName ?? "") > 0; }
    function wantsPopup(n) {
        if (!n) return false;
        const acts = (n.actions ?? []).filter(a => a.identifier !== "default");
        return acts.length > 0 || (n.canReply ?? false) || ((n.image ?? "") !== "" && !(n.image ?? "").startsWith("image://icon/")) || parseInt(n.urgency ?? "1") >= 2 || (n.progress ?? -1) >= 0;
    }
    // lock2: Do Not Disturb holds back banners, but an urgent one (battery critically low, a failing disk) still
    // shows: GNOME Shell messageTray (urgency CRITICAL bypasses busy), macOS "time-sensitive". The list surfaces
    // (Dashboard, sidebar) still take it, since the user is already looking at it there.
    readonly property bool listInhibited: (GlobalStates?.sidebarRightOpen ?? false) || listShown
    function inhibitedFor(n) { return root.popupInhibited && !(root.silent && !root.listInhibited && parseInt(n?.urgency ?? "1") >= 2); }
    readonly property bool hasCriticalPopup: root.popupList.some(n => parseInt(n?.urgency ?? "1") >= 2)
    function glance(n) { return !!n && !root.silent && !root.listShown && !root.isMuted(n.appName) && !n.popup; } // not beside an open list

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
        function setDndFor(minutes: real): void { // delta-4: turns itself off again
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
        function schedule(): string { // gap-notif-quiet
            return JSON.stringify({ enable: root.quietEnabled, from: root.quietCfg?.from, to: root.quietCfg?.to,
                days: root.quietCfg?.days, inWindow: root.quietInWindow, silent: root.silent });
        }
        // one notification by id (scripts / tests clean up after themselves): qs -c nexus ipc call notifications discard 3
        function discard(id: int): void {
            root.discardNotification(id);
        }
        // delta-2: checks without a click: the newest entries, and what a button does
        function list(n: int): string {
            return JSON.stringify(root.list.filter(x => !!x).slice(-Math.max(1, n)).map(x => ({ id: x.notificationId, app: x.appName, title: x.summary,
                popup: x.popup, live: x.notification !== null && x.notification !== undefined, actions: x.actions.map(a => `${a.identifier}=${a.text}`) })));
        }
        function invoke(id: int, action: string): void {
            root.attemptInvokeAction(id, action);
        }
        // NexusOS: dismiss every notification (Dashboard "clear all" does the same)
        function clear(): void {
            root.discardAllNotifications();
        }
    }
    property int unread: 0
    property var filePath: Directories.notificationsPath
    property list<Notif> list: []
    property var popupList: list.filter((notif) => notif?.popup); // NexusOS: null-safe (entries destroyed during a reload)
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
    // one compact write 1 s after the last change (a download ticking its progress no longer rewrites
    // the file on every tick). caelestia#2322: an unbounded history meant 15 s startups.
    readonly property int historyMax: 200
    readonly property double historyMaxAgeMs: 7 * 24 * 3600 * 1000
    function save() { saveTimer.restart(); }
    Timer {
        id: saveTimer
        interval: 1000
        onTriggered: notifFileView.setText(root.stringifyList(root.list))
    }
    Component.onDestruction: if (saveTimer.running) { try { notifFileView.setText(root.stringifyList(root.list)); } catch (e) {} }
    // drop entries past the cap or the age limit (objects are destroyed once the views have let go of them).
    // delta-2: the age limit only ran when the file was loaded, and a dropped entry stayed open on the server, so a
    // `notify-send -A` waiting for it never exited. Runs on every new notification and once an hour.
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
            if (!notif) return; // NexusOS: entries can be null while a reload tears the list down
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
        const groups = {};
        list.forEach((notif) => {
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
            groups[notif.appName].time = latestTimeForApp[notif.appName] || notif.time;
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
    signal discardAll();
    signal timeout(id: var);

	NotificationServer {
        id: notifServer
        // actionIconsSupported: true
        actionsSupported: true
        inlineReplySupported: true // delta-8: the field is ReplyField.qml on the popup card
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        bodyMarkupSupported: true
        bodySupported: true
        imageSupported: true
        keepOnReload: false
        persistenceSupported: true

        onNotification: (notification) => {
            notification.tracked = true
            // NexusOS: a replacement (same id, e.g. download progress) updates the existing entry
            const existing = root.list.find((notif) => notif?.notificationId === notification.id + root.idOffset);
            if (existing) {
                existing.notification = notification;   // keeps its time and place (no jumping while a download ticks)
                if (!existing.popup && !root.inhibitedFor(existing) && !root.isMuted(notification.appName) && root.wantsPopup(existing)) existing.popup = true;
                // lock2: a critical replacement stays up like a new critical one (it used to get a timeout)
                if (existing.popup && root.replyingId !== existing.notificationId && notification.expireTimeout != 0 && notification.urgency !== NotificationUrgency.Critical) {
                    if (existing.timer) existing.timer.restart();
                    else existing.timer = notifTimerComponent.createObject(root, { "notificationId": existing.notificationId,
                        "interval": notification.expireTimeout < 0 ? (Config?.options.notifications.timeout ?? 7000) : notification.expireTimeout });
                }
                root.triggerListChange();
                root.save();
                return;
            }
            const newNotifObject = notifComponent.createObject(root, {
                "notificationId": notification.id + root.idOffset,
                "notification": notification,
                "time": Date.now(),
            });
			root.list = [...root.list, newNotifObject];
            root.prune();

            // Popup (apps muted in Settings > Notifications only go to the list)
            // lock2: Do Not Disturb still counts it as waiting (the bar badge, the lock screen count): only an
            // open list reads it at once (macOS / GNOME keep missed banners badged while DND is on)
            if (!root.listInhibited && !root.isMuted(notification.appName)) root.unread++;
            if (!root.inhibitedFor(newNotifObject) && !root.isMuted(notification.appName) && root.wantsPopup(newNotifObject)) {
                newNotifObject.popup = true;
                if (notification.expireTimeout != 0 && notification.urgency !== NotificationUrgency.Critical) {
                    newNotifObject.timer = notifTimerComponent.createObject(root, {
                        "notificationId": newNotifObject.notificationId,
                        "interval": notification.expireTimeout < 0 ? (Config?.options.notifications.timeout ?? 7000) : notification.expireTimeout,
                    });
                }
            }
            // lock2: a transient notification (hint "transient": volume / media / "copied" toasts) that only got
            // the island glance used to stay in the history for 7 days: it leaves once the glance is over
            if (!newNotifObject.popup && newNotifObject.isTransient)
                newNotifObject.timer = notifTimerComponent.createObject(root, { "notificationId": newNotifObject.notificationId, "interval": 6000 });
            root.notify(newNotifObject);
            root.save();
        }
    }

    // lock2: dismissing or clearing notifications did not touch `unread`, so the bar badge and the lock screen
    // kept counting ones that were gone (dismiss a popup: "1 unread" with an empty list). Each entry newer than the
    // last read-all that leaves the list now takes its count with it.
    property double lastReadAt: 0
    function markAllRead() {
        root.unread = 0;
        root.lastReadAt = Date.now();
    }
    function forgetUnread(objs) {
        const n = objs.filter(x => x && (x.time ?? 0) > root.lastReadAt && !root.isMuted(x.appName)).length;
        if (n > 0) root.unread = Math.max(0, root.unread - n);
    }

    function discardNotification(id) {
        console.log("[Notifications] Discarding notification with ID: " + id);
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
        notifServer.trackedNotifications.values.forEach((notif) => {
            notif.dismiss()
        })
        root.discardAll();
    }

    // hover on a popup card pauses its timeout; leaving restarts it
    function pauseTimeout(id) {
        const n = root.list.find((notif) => notif?.notificationId === id);
        if (n?.timer) n.timer.stop();
    }
    function resumeTimeout(id) {
        const n = root.list.find((notif) => notif?.notificationId === id);
        if (n?.timer && n.popup && root.replyingId !== id) n.timer.restart();
    }

    function cancelTimeout(id) {
        const index = root.list.findIndex((notif) => notif?.notificationId === id);
        if (root.list[index]?.timer) // no timer for critical / never-expiring popups
            root.list[index].timer.stop();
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
            // verify (P2-MS-07 follow-up): the card's fly-out scales with Animation speed, so the drop waits as long
            interval: Appearance.animation.elementMoveExit.duration + 60 // 260 ms at 1x, as before
            running: true
            onTriggered: {
                const n = root.list.find(x => x?.notificationId === notificationId);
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

    // ---- delta-2: buttons for our own notifications -------------------------------------------------
    // Caelestia plugin notifdata.cpp (GPL-3.0): the notification carries the action as a hint and the shell runs it,
    // so the sender can exit. Here the hint is only a path or a page name, and the verbs are fixed: a hint never
    // carries a command. Button set: Noctalia screenshot_service.cpp notifySaved (MIT).
    function nexusActions(file, page, reminder) {
        const A = (id, text) => ({ "identifier": id, "text": text });
        if (reminder) return [A("nexus:done", Translation.tr("Done")), A("nexus:snooze", Translation.tr("Again in 10 min"))];
        if (file.startsWith("/")) {
            const image = /\.(png|jpe?g|webp)$/i.test(file), temp = /^\/(tmp|run)\//.test(file); // clipboard-only shots
            return [A("default", Translation.tr("Open")), A("nexus:open", Translation.tr("Open"))]
                .concat(image ? [A("nexus:edit", Translation.tr("Edit"))] : [])
                .concat(temp ? [] : [A("nexus:reveal", Translation.tr("Show in Files")), A("nexus:trash", Translation.tr("Delete"))]);
        }
        if (page !== "") return [A("default", Translation.tr("Open")), A("nexus:open", Translation.tr("Open %1").arg(page))];
        return [];
    }
    function runNexusAction(n, identifier) {
        if (n?.nexusReminder) {
            if (identifier === "nexus:snooze") Quickshell.execDetached([`${Quickshell.env("HOME")}/.local/bin/nexus-reminder`, "add", "10", n.summary]);
            root.discardNotification(n.notificationId);
            return true;
        }
        if (!n || (n.nexusFile === "" && n.nexusPage === "")) return false;
        const verb = identifier === "default" ? "open" : identifier.startsWith("nexus:") ? identifier.slice(6) : "";
        if (!["open", "edit", "reveal", "trash"].includes(verb)) return false;
        if (!n.nexusFile.startsWith("/")) {
            Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "page", n.nexusPage]);
            root.discardNotification(n.notificationId);
            return true;
        }
        Quickshell.execDetached(["bash", "-c", `f=$2; say() { notify-send -a Files -i dialog-information -h int:transient:1 "$@"; }
[ -e "$f" ] || { say "File not found" "\${f##*/} was moved or deleted."; exit 0; }
case "$1" in
open) exec xdg-open "$f" ;;
edit) exec swappy -f "$f" ;;
reveal) exec nautilus --select "$f" ;;
trash) gio trash -- "$f" && say "Moved to trash" "\${f##*/}" || say "Couldn't delete the file" "\${f##*/}" ;;
esac`, "nexus-notif", verb, n.nexusFile]);
        // Delete is final for the entry; after the others it stays in the list (open it now, edit it later)
        if (verb === "trash") root.discardNotification(n.notificationId);
        else if (n.popup) root.timeoutNotification(n.notificationId);
        return true;
    }

    // ---- delta-8: reply inside a notification -------------------------------------------------------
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
        // lock2: markup bodies carry entities and <br>: copy what the card shows ("&amp;" -> "&")
        const b = (n?.body ?? "").replace(/<br\s*\/?>/gi, "\n").replace(/<[^>]*>/g, "")
            .replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&#39;|&apos;/g, "'")
            .replace(/&nbsp;/g, " ").replace(/&amp;/g, "&").trim();
        const t = n?.summary ?? "";
        return b ? (t ? `${t}\n${b}` : b) : t;
    }

    function attemptInvokeAction(id, notifIdentifier) {
        if (notifIdentifier === "inline-reply") { root.startReply(id); return; }
        if (root.runNexusAction(root.list.find(n => n?.notificationId === id), notifIdentifier)) return;
        console.log("[Notifications] Attempting to invoke action with identifier: " + notifIdentifier + " for notification ID: " + id);
        const notifServerIndex = notifServer.trackedNotifications.values.findIndex((notif) => notif.id + root.idOffset === id);
        console.log("Notification server index: " + notifServerIndex);
        if (notifServerIndex !== -1) {
            const notifServerNotif = notifServer.trackedNotifications.values[notifServerIndex];
            const action = notifServerNotif.actions.find((action) => action.identifier === notifIdentifier);
            // console.log("Action found: " + JSON.stringify(action));
            action.invoke()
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
        refresh()
    }

    FileView {
        id: notifFileView
        path: Qt.resolvedUrl(filePath)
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
            root.list = saved.map((notif) => {
                return notifComponent.createObject(root, {
                    "notificationId": notif.notificationId,
                    // an app's own actions are meaningless once the server no longer tracks it; ours (from the hint) still work
                    "nexusFile": notif.nexusFile ?? "",
                    "nexusPage": notif.nexusPage ?? "",
                    "nexusReminder": notif.nexusReminder ?? false,
                    "appIcon": notif.appIcon,
                    "appName": notif.appName,
                    "body": notif.body,
                    "image": notif.image,
                    "summary": notif.summary,
                    "time": notif.time,
                    "urgency": notif.urgency,
                });
            });
            // Find largest notificationId
            let maxId = 0
            root.list.forEach((notif) => {
                maxId = Math.max(maxId, notif?.notificationId ?? 0)
            })

            console.log("[Notifications] File loaded")
            root.idOffset = maxId
            // lock2: the saved history counts as read (unread starts at 0), so dismissing an old entry takes nothing off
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

